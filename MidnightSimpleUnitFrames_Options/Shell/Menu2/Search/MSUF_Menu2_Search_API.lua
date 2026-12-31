--- Search public API wiring and page registration.

local _, MSUF = ...
MSUF = MSUF or (_G.MSUF_NS) or {}

local M = MSUF.MSUF2 or _G.MSUF2
if not M then return end

local Search = M.Search or {}
M.Search = Search

local API = Search._CoreAPI
if type(API) ~= "table" then return end

Search.SearchPlaceholderText = API.SearchPlaceholderText
Search.SearchBoxHasText = API.SearchBoxHasText
Search.RefreshSearchPlaceholder = API.RefreshSearchPlaceholder
Search.UpdateSearchPlaceholder = API.UpdateSearchPlaceholder
Search.MarkIndexDirty = API.MarkSearchIndexDirty
Search.CancelBackgroundIndex = API.CancelSearchBackgroundIndex
Search.ClearRegistryPage = API.ClearSearchRegistryPage
Search.BumpInputSerial = API.BumpSearchInputSerial
Search.RefreshResultsPage = API.RefreshSearchResultsPage
Search.ScheduleInputQuery = API.ScheduleSearchInputQuery
Search.RunInputQuery = API.RunSearchInputQuery
Search.OpenResults = API.OpenSearchResults
Search.OpenTarget = API.OpenSearchTarget
Search.WarmIndex = API.WarmSearchIndex
Search.SearchPages = API.SearchPages
Search.GetFAQRecords = API.GetFAQRecords
Search.TrimText = API.TrimText
Search.ShortLabel = API.ShortLabel
local Routing = Search._RoutingAPI
if type(Routing) == "table" then
    Search.RouteForTarget = Routing.SearchRouteForTarget
    Search.ApplyRoute = Routing.ApplySearchRoute
end

if M.RegisterPage and API.BuildSearchPage then
    M.RegisterPage("search", { title = "Search", build = API.BuildSearchPage, version = 1 })
end

local GROUP_KINDS = { "party", "raid", "mythicraid" }
local UNIT_SCOPES = {
    { db = "player", page = "uf_player" },
    { db = "target", page = "uf_target" },
    { db = "focus", page = "uf_focus" },
    { db = "targettarget", page = "uf_targettarget" },
    { db = "focustarget", page = "uf_focustarget" },
    { db = "pet", page = "uf_pet" },
    { db = "pettarget", page = "uf_pettarget" },
    { db = "boss1", page = "uf_boss" },
    { db = "arena1", page = "uf_arena" },
}
local CORNER_SLOTS = { "TL", "TR", "BL", "BR", "C" }
local DEBUFF_PRESETS = { SATED = true, DESERTER = true, CHALLENGE_DEBUFFS = true }
local HEALER_PRESETS = {
    PRESERVATION_EVOKER = true, AUGMENTATION_EVOKER = true, RESTO_DRUID = true,
    DISC_PRIEST = true, HOLY_PRIEST = true, MISTWEAVER_MONK = true,
    RESTO_SHAMAN = true, HOLY_PALADIN = true,
}

local function PlainString(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function SafeSpellName(spellID)
    spellID = tonumber(spellID)
    if not spellID or spellID <= 0 then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local name = PlainString(C_Spell.GetSpellName(spellID))
        if name then return name end
    end
    if GetSpellInfo then
        local name = PlainString(GetSpellInfo(spellID))
        if name then return name end
    end
    return nil
end

local function SortedKeys(tbl)
    local keys = {}
    for key in pairs(type(tbl) == "table" and tbl or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

local function PushText(list, seen, value)
    if type(value) ~= "string" or value == "" then return end
    local key = value:lower()
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = value
end

local function PushTranslated(list, seen, value)
    if type(value) ~= "string" or value == "" then return end
    PushText(list, seen, value)
    if M.Tr then PushText(list, seen, M.Tr(value)) end
end

local function TrackableSpellIDs(si, specKey, info)
    local ids, seen = {}, {}
    local function Add(raw)
        local id = tonumber(raw)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    if type(info) == "table" then
        Add(info.spellID or info.spellId or info.id)
        local auraName = info.name
        if auraName then
            if si.SpellIDs and si.SpellIDs[specKey] then Add(si.SpellIDs[specKey][auraName]) end
            if si.SecretSpellIDs and si.SecretSpellIDs[specKey] then Add(si.SecretSpellIDs[specKey][auraName]) end
            local alts = si.AltSpellIDs and si.AltSpellIDs[specKey]
            for altID, mapped in pairs(type(alts) == "table" and alts or {}) do
                if mapped == auraName then Add(altID) end
            end
            Add(auraName)
        end
    end
    return ids
end

local function SupportsGroup(kind)
    local client = MSUF.Client
    return not (client and client.SupportsGroupKind) or client.SupportsGroupKind(kind) == true
end

local function Tr(text)
    return M.Tr and M.Tr(text) or text
end

-- Search actions are cold. Use the same session and popup router as the HUD.
-- A request must describe a whole frame. "Target name font size" still belongs
-- to the editor, and two unrelated unit names must never pick the first one.
local editUnits = {
    player = "Player", target = "Target", focus = "Focus", pet = "Pet", boss = "Boss", arena = "Arena",
    targettarget = "Target of Target", focustarget = "Focus Target", pettarget = "Pet Target",
    gf_party = "Party", gf_raid = "Raid", gf_mythicraid = "Mythic Raid",
    classpower = "Class resource", timer = "Combat Timer", combatState = "Combat Enter/Leave",
}
local editVerbs = {
    esES = "mover muevo redimensionar posicionar ajustar", frFR = "déplacer redimensionner agrandir",
    ptBR = "mover redimensionar posicionar ajustar", itIT = "spostare ridimensionare sposta",
    ruRU = "переместить передвинуть изменить расположение", koKR = "이동 위치 크기",
    zhCN = "拖动 挪动 移动 缩放", zhTW = "拖曳 移動 縮放",
}
local editFiller = {
    esES = "como puedo el la un una de del mi al marco marcos quisiera donde cambiar",
    frFR = "comment puis je la le les l du des de mon ma cadre cadres changer",
    ptBR = "como posso o a de do da meu minha quadro unidade alterar",
    itIT = "come posso il la di del della mio riquadro dimensioni cambiare",
    ruRU = "как можно мне рамку рамки фрейм фрейма цели игрока",
    koKR = "의 을 를 은 는 프레임 어떻게 하나요 변경 조절 하고 싶어요",
    zhCN = "我 如何 怎么 可以 调整 更改 的 框体 框架 单位", zhTW = "我 如何 怎麼 可以 調整 變更 的 框架 單位",
}
local editLexicon
local function EditWords()
    local locale = Search.Text.SearchEffectiveLocale()
    if editLexicon and editLexicon.locale == locale then return editLexicon end
    if locale == "esMX" then locale = "esES" end
    local lex = { locale = Search.Text.SearchEffectiveLocale(), phrases = {}, compact = locale == "koKR" or locale:sub(1, 2) == "zh" }
    local function Add(phrase, value)
        local text = Search.Text.NormalizeSearchText(phrase)
        if text == "" or lex[text] then return end
        lex[text] = value
        if lex.compact and text:find("[\128-\255]") or text:find(" ", 1, true) then
            lex.phrases[#lex.phrases + 1] = text
        end
    end
    local function Words(words, value)
        for word in words:gmatch("%S+") do Add(word, value) end
    end
    local function Named(label, value)
        Add(label, value)
        Add(Tr(label), value)
    end
    Named("Edit Mode", "edit")
    Named("MSUF Edit Mode", "edit")
    for _, label in ipairs({ "Move", "Position", "Size", "Width", "Height" }) do Named(label, "move") end
    Named("Castbar", "cast")
    Named("Auras", "aura")
    Add("cast bar", "cast")
    Add("cast bars", "cast")
    Add("my own health bar", "player")
    Add("my health bar", "player")
    Add("eigene lebensanzeige", "player")
    Add("eigene lebensleiste", "player")
    Add("class power", "classpower")
    Add("class resources", "classpower")
    for key, label in pairs(editUnits) do
        Named(label, key)
        if key ~= "timer" and key ~= "combatState" then
            Add(key, key)
            Add(key .. "frame", key)
        end
    end
    for de, key in pairs({ spieler = "player", ziel = "target", fokus = "focus", begleiter = "pet", gruppe = "gf_party",
        gruppen = "gf_party", raid = "gf_raid", boss = "boss", fokusziel = "focustarget", begleiterziel = "pettarget" }) do
        Add(de, key)
        Add(de .. "balken", key)
        Add(de .. "rahmen", key)
        Add(de .. "rahmens", key)
        Add(de .. "zauberleiste", "castbar_" .. key)
    end
    Add("ziel des ziels", "targettarget")
    Add("bearbeitungsmodus", "edit")
    Words("editmode", "edit")
    Words("resize sizing positioning reposition bigger smaller groesse groesser kleiner vergroessern verkleinern verschiebe", "move")
    Words("verschieben bewegen positionieren positionierung breite hoehe breiter schmaler hoeher flacher", "move")
    Words("drag wider narrower thinner thicker taller shorter larger", "move")
    Words("zauberleiste zauberleisten zauberbalken castbars", "cast")
    Words("aura auren", "aura")
    Words("partyframes gruppenfenster gruppenfenstern", "gf_party")
    Words("raidframes", "gf_raid")
    Words("frame frames unitframe unitframes rahmen lebensbalken gesundheitsbalken", "frame")
    if locale == "ruRU" then Add("цели", "target") Add("игрока", "player") end
    Words(editVerbs[locale] or "", "move")
    Words("how do i can could you please show me change set make my a an the of for on where to open start msuf unit", "skip")
    Words("wie kann ich bitte mir wo aendere aendern mache machen oeffne starten mein meine meinen meiner meines der den des dem die das von im", "skip")
    Words("stelle stellen ein", "skip")
    Words(editFiller[locale] or "", "skip")
    table.sort(lex.phrases, function(a, b) return #a > #b end)
    editLexicon = lex
    return lex
end

local function UnitBar(word)
    if editUnits[word] and word ~= "timer" then return word .. " frame" end
end

local function EditSubject(text)
    -- A bare unit bar refers to the frame. Leave qualified bars (power, cast, etc.) to their own controls.
    text = text:gsub(" outta the way$", ""):gsub(" out of the way$", "")
    if text:find(" bar", 1, true) then text = text:gsub("%f[%a](%a+) bars?%f[%A]", UnitBar) end
    if text:find("covering", 1, true) then
        text = text:gsub(" keeps covering .- where ", " where "):gsub(" it$", "")
    end
    if text:find("meiner lebensbalken", 1, true) or text:find("meines lebensbalkens", 1, true) then
        text = text:gsub("meiner lebensbalken", "spielerrahmen"):gsub("meines lebensbalkens", "spielerrahmen")
    end
    local lex = EditWords()
    local action, scope, part, frame
    local function Read(token)
        if type(token) ~= "string" then return false end
        if token == "edit" then action = "edit"
        elseif token == "move" then action = action or token
        elseif token == "frame" then frame = true
        elseif token == "cast" or token == "aura" then
            if part and part ~= token then return false end
            part = token
        elseif token ~= "skip" then
            if not token or scope and scope ~= token then return false end
            scope = token
        end
        return true
    end
    text = " " .. text .. " "
    for i = 1, #lex.phrases do
        local phrase = lex.phrases[i]
        local pattern = lex.compact and phrase or " " .. phrase .. " "
        local first, last = text:find(pattern, 1, true)
        if first then
            if not Read(lex[phrase]) then return end
            text = text:sub(1, first - 1) .. " " .. text:sub(last + 1)
        end
    end
    for word in text:gmatch("%S+") do if not Read(lex[word]) then return end end
    if not action then return end
    if not scope and not part then
        if action == "edit" or frame then return "" end
        return
    end
    if part then scope = (part == "cast" and "castbar_" or "aura_") .. (scope or "player") end
    if scope == "timer" then return "external:msuf_gameplay:combat_timer" end
    if scope == "combatState" then return "external:msuf_gameplay:combat_state" end
    return scope
end

local function CanEdit(key)
    local em = MSUF.EditModeController
    if not (em and em.State and em.Popups) then return false end
    if key == "" then return true end
    if key:sub(1, 3) == "gf_" then
        return MSUF.Client.SupportsGroupKind(key:sub(4)) and MSUF.Optional("MSUF_EM2_ShowGFPopup") ~= nil
    end
    local aura = key:match("^aura_(%a+)$")
    if aura then
        return aura ~= "pet" and em.Util.NormalizeSimpleUnit(aura, true) and M.SupportsUnitPage("uf_" .. aura)
    end
    local cfg = em.Registry.Get(key)
    if not cfg then return false end
    if cfg.popupType == "external" then return cfg.isEnabled and cfg.isEnabled() end
    if cfg.popupType == "resource" then return cfg.getFrame and cfg.getFrame() ~= nil end
    local unit = key:gsub("^castbar_", "")
    return editUnits[unit] ~= nil and M.SupportsUnitPage("uf_" .. unit)
end

function Search.AddEditResult(input, rows, limit)
    local key = EditSubject(Search.Text.NormalizeSearchText(input))
    if not key or not CanEdit(key) then return rows end
    local label = Tr("MSUF Edit Mode")
    if key ~= "" then
        local cfg = MSUF.EditModeController.Registry.Get(key)
        local unit = key:match("^aura_(%a+)$") or key:match("^castbar_(%a+)$")
        local name = editUnits[unit or key] or (cfg and cfg.label)
        if not name then return rows end
        label = label .. " - " .. Tr(name)
        if unit then label = label .. " " .. Tr(key:sub(1, 5) == "aura_" and "Auras" or "Castbar") end
    end
    local rec = { editKey = key, label = label, key = "home", kind = "button", searchIdentity = "edit:" .. key,
        hint = Tr("Position") .. " / " .. Tr("Size"), score = 0, labelNorm = Search.Text.NormalizeSearchText(label) }
    local rank = rows[1] and rows[1].kind ~= "page" and rows[1].exactQueryHit and 2 or 1
    -- Only the plain settings are cached. A mover can appear or disappear
    -- between two searches without changing any indexed labels.
    local combined = {}
    for i = 1, math.min(#rows, limit - 1) do combined[i] = rows[i] end
    table.insert(combined, rank, rec)
    return combined
end

function Search.StartEdit(key)
    local ctx = Search._RenderContext
    if ctx.SearchCombatLocked() or not (M.frame and M.frame:IsShown()) or not CanEdit(key) then return false end
    local em = MSUF.EditModeController
    local state = em.State
    if not state.Open(key ~= "" and key or nil) then return false end
    if key ~= "" then
        state.After("EditMode.SearchPopup", 0, function()
            if ctx.SearchCombatLocked() or not state.IsActive() or state.GetProvider() ~= "msuf"
                or state.GetUnitKey() ~= key or not CanEdit(key) then return end
            em.Popups.Open(key, em.Movers.Get(key))
        end)
    end
    M.SearchBridge.EmptySearchField()
    M.ParkMenuForEditMode()
    return true
end

-- Only a separate, clearly labelled button can change a setting. A normal
-- result click or Enter still navigates. Do not infer writes from a DB path.
local gameplaySwitches = {
    ["gameplay.enableCombatTimer"] = "enableCombatTimer",
    ["gameplay.enableCombatStateText"] = "enableCombatStateText",
    ["gameplay.enableCombatCrosshair"] = "enableCombatCrosshair",
}
-- A control can be shared by several settings. Keep each lazy editor catalog
-- scoped to the frame or group requested by the exact search target.
local editorRows
local function StatusSwitch(rows, unit, target)
    local value, key = target.prepareValue, target.settingKey
    if not value or not key or target.prepareKind ~= "unitStatus" then return end
    local views = rows.statusViews
    if not views then views = {} rows.statusViews = views end
    local setting = views[value]
    if not setting then
        setting = M.UnitEditor.StatusSwitch(unit, rows.statusRow, value)
        if not setting then return end
        views[value] = setting
    end
    if setting.savedKey == key then return setting end
end

local function EditorSwitch(rec)
    local target = rec.exactTarget
    local control = target and target.controlId
    if not control then return end
    local unit = rec.key:match("^uf_(%a+)$")
    local scope, editor = unit, "Unit frames"
    if not scope and rec.key:match("^gf_") then
        scope = target.settingKey and target.settingKey:match("^gf_(%a+)%.")
        if not (scope == "party" or scope == "raid" or scope == "mythicraid") or not SupportsGroup(scope) then return end
        editor = "Party/Raid"
    end
    if not scope then return end
    if not (M.EditorCatalog and M.EditorSpecs) or target.pageKey and target.pageKey ~= rec.key
        or target.editorScope and target.editorScope ~= scope then return end
    if not editorRows then editorRows = { bindings = {} } end
    local cacheKey = unit or "gf_" .. scope
    local rows = editorRows[cacheKey]
    if not rows then
        rows = {}
        editorRows[cacheKey] = rows
        for _, part in ipairs(M.EditorCatalog.Scope(editor, scope)) do
            for _, group in ipairs(part.groups) do
                for _, row in ipairs(group.rows) do
                    if (row.page == rec.key or not unit and row.page:match("^gf_")) and (row.kind == "toggle" or row.kind == "check") then
                        if row.section == "status_icons" and row.control:match("%.unit%.status%.selected%.enabled$") then
                            rows.statusRow = rows.statusRow or row
                        else
                            row.nextView = rows[row.control]
                            rows[row.control] = row
                        end
                    end
                end
            end
        end
    end
    local row, found = rows[control]
    if not row and rows.statusRow and control == rows.statusRow.control then found = StatusSwitch(rows, unit, target) end
    local key, kind, value = target.settingKey, target.prepareKind, target.prepareValue
    while row do
        if row.page == rec.key and ((not value or value == row.prepareValue) and (not kind or kind == row.prepareKind)
            or not unit and kind == "groupScope" and value == scope and not row.prepareKind)
            and (not key or key == row.key or key:match("^(general%.%a*[Cc]astbar%a*Backend)BeforeHide$") == row.key) then
            if found then return end
            found = row
        end
        row = row.nextView
    end
    if not found or found.prepareKind == "unitAuraWorkspace" and not M.UnitEditorAuraRows.IsAvailable(found) then return end
    local access = M.EditorSpecs.RowAccess(found, cacheKey, editorRows.bindings)
    if access and (access.kind == "toggle" or access.kind == "check") and access.enabled() then return access end
end

-- The editor rows behind result switches: built on the first painted switch, dropped when the menu closes.
function Search.ReleaseSwitchRows() editorRows = nil end

local function ReadOrSetSwitch(rec, value)
    if not rec or rec.kind ~= "toggle" or Search._RenderContext.SearchCombatLocked() then return end
    -- A folded row stands for several frames or bars; one switch would change only the first, so it only opens.
    if rawget(rec, "foldMembers") then return end
    local provider = rec.providerRow
    if provider and type(provider.searchSwitch) == "function" then return provider.searchSwitch(provider, value) end
    local access = not provider and EditorSwitch(rec)
    if access then
        if value ~= nil then
            -- The editor's own write: history (undo) and the page's apply, as a click on the page.
            access.write(value)
            if M.activeKey == rec.key then M.RepaintPageAfterDataChange(rec.key, "search", { inPlace = true }) end
        end
        return access.get() == true
    end
    if rec.key ~= "gameplay" or provider then return end
    local key = gameplaySwitches[Search.StaticIndex.TargetField(rec, "settingKey")]
    if not key then return end
    local page = M.AdvancedPage
    local settings = page.Gameplay()
    if value ~= nil then
        page.SetValue(settings, key, value, M.ApplyGameplay)
        if M.activeKey == "gameplay" then M.RepaintPageAfterDataChange("gameplay", "search", { inPlace = true }) end
    end
    return settings[key] == true
end

local function SetSwitchLabel(button, value)
    button._current = value
    M.Theme.SetTranslatedText(button._msuf2Label, Tr(value and "On" or "Off"))
    if button.SetActive then button:SetActive(value == true) end
end

local paintedSwitches = {}
local function ClickSwitch(button)
    local rec = button._result
    if not rec or not button:IsVisible() or M.searchResultsPending or button._query ~= M.searchResultsQuery
        or not M.searchResults
        or not (M.frame and M.frame:IsShown()) or Search._RenderContext.SearchCombatLocked() then return end
    -- A provider or profile may have changed since this button was painted.
    for _, current in ipairs(M.searchResults) do
        if current == rec then
            local value = ReadOrSetSwitch(rec)
            if value == nil then button:Hide() return end
            if value == button._current then value = ReadOrSetSwitch(rec, not value) end
            if value == nil then return end
            local field = Search.StaticIndex.TargetField
            local key = field(rec, "settingKey")
            for other in pairs(paintedSwitches) do
                if other._result == rec or key and field(other._result, "settingKey") == key then
                    SetSwitchLabel(other, value)
                end
            end
            return
        end
    end
end

function Search.PaintSwitch(parent, rec, query, inline)
    local button = parent._msuf2SearchSwitch
    local value = ReadOrSetSwitch(rec)
    if type(value) ~= "boolean" then
        if button then
            paintedSwitches[button] = nil
            button:Hide()
            button._result, button._query = nil, nil
        end
        return 0
    end
    if not button then
        button = M.Theme.Button(parent, "", 114, 22, { history = false, noSearch = true })
        if inline then button:SetPoint("RIGHT", parent, "RIGHT", -6, 0)
        else button:SetPoint("LEFT", parent, "RIGHT", 6, 0) end
        button:SetFrameLevel(parent:GetFrameLevel() + 2)
        button:SetScript("OnClick", ClickSwitch)
        parent._msuf2SearchSwitch = button
    end
    paintedSwitches[button] = true
    button._result, button._query = rec, query
    SetSwitchLabel(button, value)
    button:Show()
    return 120
end

local function PageBreadcrumb(pageKey)
    if M.NavPath then
        local path = M.NavPath(pageKey)
        if type(path) == "string" and path ~= "" and path ~= pageKey then return path end
    end
    if pageKey == "gf_auras" or pageKey == "gf_indicators" then return Tr("Group Frames") end
    local unit = pageKey and pageKey:match("^uf_(.+)$")
    if unit then
        local info = M.UnitPage and M.UnitPage.UNIT_PAGES and M.UnitPage.UNIT_PAGES[pageKey]
        return Tr(info and info.title or unit)
    end
    return Tr(pageKey or "")
end

local function EmitSpellIndicatorRow(emit, label, groupCrumb, sectionLabel, specDisplayTr, prepareValue, kw)
    emit({
        pageKey = "gf_auras", kind = "button", label = label,
        section = sectionLabel .. " - " .. specDisplayTr,
        hint = groupCrumb .. " > " .. sectionLabel .. " > " .. specDisplayTr,
        sectionId = "gf_auras_spell_indicators",
        prepareKind = "groupSpellIndicator",
        prepareValue = prepareValue,
        keywords = kw,
    })
end

-- The rows are built in steps, so a slow client can spread them over several frames: a step handles the next entry of
-- its list and answers true while entries are left.
local function Each(steps, list, handle)
    local k = 0
    steps[#steps + 1] = function()
        k = k + 1
        if list[k] ~= nil then handle(list[k]) end
        return k < #list
    end
end

local function EmitSpellIndicatorRows(steps, emit, seenIDs)
    if not M.PageDescriptor("gf_auras") then return end
    local si = MSUF.GF and MSUF.GF.SpellIndicators
    if not (si and type(si.TrackableAuras) == "table") then return end
    local specInfo = type(si.SpecInfo) == "table" and si.SpecInfo or {}
    local emitted = {}
    local groupCrumb = PageBreadcrumb("gf_auras")
    local sectionLabel = Tr("Spell indicators")
    for _, specKey in ipairs(SortedKeys(si.TrackableAuras)) do
        local list = si.TrackableAuras[specKey]
        local sInfo = specInfo[specKey]
        local specDisplay = type(sInfo) == "table" and sInfo.display or specKey
        local specDisplayTr = Tr(specDisplay)
        Each(steps, type(list) == "table" and list or {}, function(info)
            local auraName = type(info) == "table" and info.name or nil
            if auraName and auraName ~= "" and info.custom ~= true then
                local ids = TrackableSpellIDs(si, specKey, info)
                local liveName = ids[1] and SafeSpellName(ids[1]) or nil
                local english = PlainString(info.display) or auraName
                local label = liveName or Tr(english)
                local kw, kwSeen = {}, {}
                PushTranslated(kw, kwSeen, english)
                PushText(kw, kwSeen, auraName)
                PushText(kw, kwSeen, liveName)
                PushTranslated(kw, kwSeen, specDisplay)
                PushTranslated(kw, kwSeen, "Spell indicators")
                PushText(kw, kwSeen, "spell icon")
                PushText(kw, kwSeen, "spell icons")
                for j = 1, #ids do
                    seenIDs[ids[j]] = true
                    PushText(kw, kwSeen, tostring(ids[j]))
                    PushText(kw, kwSeen, SafeSpellName(ids[j]))
                end
                emitted[specKey .. "\031" .. auraName] = true
                EmitSpellIndicatorRow(emit, label, groupCrumb, sectionLabel, specDisplayTr, ":" .. specKey .. ":" .. auraName, kw)
            end
        end)
    end
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return end
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = SupportsGroup(kind) and db["gf_" .. kind]
        local specs = type(gf) == "table" and type(gf.spellIndicators) == "table" and gf.spellIndicators.specs or nil
        local scopedCrumb
        for _, specKey in ipairs(SortedKeys(specs)) do
            local specCfg = specs[specKey]
            local sInfo = specInfo[specKey]
            local specDisplay = type(sInfo) == "table" and sInfo.display or specKey
            local specDisplayTr = Tr(specDisplay)
            Each(steps, SortedKeys(specCfg), function(auraName)
                local entry = specCfg[auraName]
                if type(entry) ~= "table" or (entry.custom ~= true and not tonumber(auraName)) then return end
                local prepareValue = kind .. ":" .. specKey .. ":" .. auraName
                if not emitted[specKey .. "\031" .. auraName] and not emitted[prepareValue] then
                    local primary = tonumber(entry.spellID) or tonumber(auraName)
                    local liveName = SafeSpellName(primary)
                    local label = liveName or PlainString(entry.display) or tostring(primary or auraName)
                    local kw, kwSeen = {}, {}
                    PushText(kw, kwSeen, label)
                    PushText(kw, kwSeen, PlainString(entry.display))
                    PushTranslated(kw, kwSeen, specDisplay)
                    PushTranslated(kw, kwSeen, "Spell indicators")
                    PushText(kw, kwSeen, "custom buff")
                    PushText(kw, kwSeen, "spell icon")
                    if primary then PushText(kw, kwSeen, tostring(primary)) end
                    if type(entry.spells) == "string" then
                        for idText in entry.spells:gmatch("%d+") do
                            PushText(kw, kwSeen, idText)
                            PushText(kw, kwSeen, SafeSpellName(idText))
                        end
                    end
                    emitted[prepareValue] = true
                    -- The result list distinguishes buttons without control IDs by their hint and label.
                    scopedCrumb = scopedCrumb or (groupCrumb .. " > " .. Tr(editUnits["gf_" .. kind]))
                    EmitSpellIndicatorRow(emit, label, scopedCrumb, sectionLabel, specDisplayTr, prepareValue, kw)
                end
            end)
        end
    end
end

local function EmitCuratedSpellMap(steps, emit, dataMap, pageKey, partName, sectionId, extraWords, seenIDs)
    if type(dataMap) ~= "table" or not M.PageDescriptor(pageKey) then return end
    local section = Tr(partName)
    local hint = PageBreadcrumb(pageKey) .. " > " .. section
    local byName = {}
    local order = {}
    Each(steps, SortedKeys(dataMap), function(classKey)
        local entries = dataMap[classKey]
        for i = 1, type(entries) == "table" and #entries or 0 do
            local item = entries[i]
            local id, english = type(item) == "table" and tonumber(item[1]) or nil, type(item) == "table" and PlainString(item[2]) or nil
            if id and english and english ~= "Defensive" then
                local bucket = byName[english]
                if not bucket then
                    bucket = { english = english, ids = {}, seen = {} }
                    byName[english] = bucket
                    order[#order + 1] = bucket
                end
                if not bucket.seen[id] then
                    bucket.seen[id] = true
                    bucket.ids[#bucket.ids + 1] = id
                end
                if type(item[3]) == "table" then
                    for k = 1, #item[3] do
                        local aliasID = tonumber(item[3][k])
                        if aliasID and not bucket.seen[aliasID] then
                            bucket.seen[aliasID] = true
                            bucket.ids[#bucket.ids + 1] = aliasID
                        end
                    end
                end
            end
        end
    end)
    Each(steps, order, function(bucket)
        local liveName = SafeSpellName(bucket.ids[1])
        local label = liveName or bucket.english
        local kw, kwSeen = {}, {}
        PushText(kw, kwSeen, bucket.english)
        PushText(kw, kwSeen, liveName)
        PushTranslated(kw, kwSeen, partName)
        for j = 1, #bucket.ids do
            local id = bucket.ids[j]
            if seenIDs then seenIDs[id] = true end
            PushText(kw, kwSeen, tostring(id))
            PushText(kw, kwSeen, SafeSpellName(id))
        end
        for j = 1, #extraWords do PushText(kw, kwSeen, extraWords[j]) end
        emit({
            pageKey = pageKey, kind = "button", label = label,
            section = section, hint = hint, sectionId = sectionId,
            prepareKind = "coreAuraTarget", prepareValue = partName,
            keywords = kw,
        })
    end)
end

local function EmitGroupHighlightsRows(steps, emit, seenIDs)
    local a3 = MSUF.MSUF_Auras3
    if not (a3 and a3.GetGroupHighlightsSpellIDHash and M.PageDescriptor("gf_auras")) then return end
    local hash = a3.GetGroupHighlightsSpellIDHash()
    local section = Tr("Group Highlights")
    local hint = PageBreadcrumb("gf_auras") .. " > " .. section
    local emittedNames = {}
    Each(steps, SortedKeys(hash), function(spellID)
        local id = tonumber(spellID)
        if id and id > 0 and not seenIDs[id] then
            local liveName = SafeSpellName(id)
            if liveName and not emittedNames[liveName] then
                emittedNames[liveName] = true
                local kw, kwSeen = {}, {}
                PushText(kw, kwSeen, liveName)
                PushText(kw, kwSeen, tostring(id))
                PushTranslated(kw, kwSeen, "Group Highlights")
                PushText(kw, kwSeen, "external")
                PushText(kw, kwSeen, "externals")
                PushText(kw, kwSeen, "cooldown")
                emit({
                    pageKey = "gf_auras", kind = "button", label = liveName,
                    section = section, hint = hint, sectionId = "gf_auras_highlights",
                    prepareKind = "coreAuraTarget", prepareValue = "Buffs",
                    keywords = kw,
                })
            end
        end
    end)
end

local function EmitAuraPresetRows(steps, emit)
    local a3 = MSUF.MSUF_Auras3
    local model = a3 and a3.MenuModel
    if not (model and model.BlacklistPresetValues and model.BlacklistSpellValues and M.PageDescriptor("uf_player")) then return end
    local presets = model.BlacklistPresetValues()
    local section = Tr("Aura lists")
    local hint = PageBreadcrumb("uf_player") .. " > " .. section
    Each(steps, type(presets) == "table" and presets or {}, function(item)
        if type(item) == "table" and not item.header and type(item.value) == "string" and item.value ~= "" then
            local kw, kwSeen = {}, {}
            PushTranslated(kw, kwSeen, item.text)
            PushTranslated(kw, kwSeen, "Blacklist")
            PushTranslated(kw, kwSeen, "Aura lists")
            PushText(kw, kwSeen, "preset")
            if not HEALER_PRESETS[item.value] then
                PushText(kw, kwSeen, item.tooltip)
                local spells = model.BlacklistSpellValues(item.value)
                for j = 1, math.min(type(spells) == "table" and #spells or 0, 14) do
                    local s = spells[j]
                    if type(s) == "table" and s.value then
                        PushText(kw, kwSeen, s.value)
                        PushText(kw, kwSeen, SafeSpellName(s.value))
                    end
                end
            end
            local lane = DEBUFF_PRESETS[item.value] and "debuff" or "buff"
            emit({
                pageKey = "uf_player", kind = "button",
                label = Tr(item.text),
                section = section, hint = hint, sectionId = "uf_player_aura_lists",
                prepareKind = "coreAuraList", prepareValue = lane,
                keywords = kw,
            })
        end
    end)
end

local SAVED_SLOT_LABELS = { TL = "Top left", TR = "Top right", BL = "Bottom left", BR = "Bottom right", C = "Center" }

local function EmitSavedSpellID(emit, seen, pageKey, section, sectionId, prepareKind, prepareValue, spellID, extraWord, detail, group)
    local id = tonumber(spellID)
    if not id or id <= 0 then return end
    local dedupe = pageKey .. "\031" .. prepareValue .. "\031" .. id
    if seen[dedupe] then return end
    seen[dedupe] = true
    local liveName = SafeSpellName(id)
    local label = liveName or ("Spell " .. id)
    -- Keep the spell name intact. Different lists and slots need distinct visible paths.
    local path = section
    if detail then path = path .. " / " .. Tr(detail) end
    local kw, kwSeen = {}, {}
    PushText(kw, kwSeen, liveName)
    PushText(kw, kwSeen, tostring(id))
    PushText(kw, kwSeen, section)
    PushText(kw, kwSeen, extraWord)
    emit({
        pageKey = pageKey, kind = "button", label = label,
        section = section, hint = PageBreadcrumb(pageKey) .. " > " .. path,
        sectionId = sectionId, editorScope = group,
        prepareKind = prepareKind, prepareValue = prepareValue,
        keywords = kw,
    })
end

--- A blacklist saved before the split serves each lane that has no table of its own.
local function EffectiveLane(blacklist, lane)
    return type(blacklist[lane]) == "table" and blacklist[lane] or blacklist
end

--- The saved custom aura containers of a unit frame scope ("player", "boss", ...).
local function SavedContainers(db, scope)
    local root = type(db.auras3) == "table" and db.auras3.customContainers
    local record = type(root) == "table" and type(root.perUnit) == "table" and root.perUnit[scope]
    return type(record) == "table" and type(record.items) == "table" and record.items or nil
end

local function EmitSavedAuraRows(steps, emit)
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return end
    local seen, saved = {}, {}
    local function Add(...) saved[#saved + 1] = { ... } end
    local blacklistLabel = M.Tr and M.Tr("Aura lists") or "Aura lists"
    local perUnit = type(db.auras3) == "table" and type(db.auras3.perUnit) == "table" and db.auras3.perUnit or nil
    if perUnit then
        for _, unitInfo in ipairs(UNIT_SCOPES) do
            local pu = M.PageDescriptor(unitInfo.page) and perUnit[unitInfo.db]
            if type(pu) == "table" then
                local bl = type(pu.blacklist) == "table" and pu.blacklist or nil
                if bl then
                    local lanes = { { EffectiveLane(bl, "buffs"), "buff" }, { EffectiveLane(bl, "debuffs"), "debuff" } }
                    for i = 1, #lanes do
                        local spells = lanes[i][1].spells
                        for _, idKey in ipairs(SortedKeys(spells)) do
                            if spells[idKey] then
                                Add(unitInfo.page, blacklistLabel, unitInfo.page .. "_aura_lists",
                                    "coreAuraList", lanes[i][2], idKey, "blacklist", lanes[i][2] == "buff" and "Buffs" or "Debuffs")
                            end
                        end
                    end
                end
            end
        end
    end
    local model = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.MenuModel
    for _, unitInfo in ipairs(UNIT_SCOPES) do
        local items = model and M.PageDescriptor(unitInfo.page) and SavedContainers(db, unitInfo.page:sub(4))
        for idx = 1, items and (unitInfo.db == "pet" and 3 or 4) or 0 do
            local partName = idx <= 3 and ("Custom container " .. idx) or (unitInfo.db == "player" and "Defensive Buffs" or "Dots on target")
            local spells = model.CustomContainerSpellSet(items[idx])
            for _, spellID in ipairs(SortedKeys(spells)) do
                Add(unitInfo.page, M.Tr and M.Tr(partName) or partName,
                    unitInfo.page .. "_custom_" .. idx, "coreAuraTarget", partName, spellID, "whitelist")
            end
        end
    end
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = SupportsGroup(kind) and db["gf_" .. kind]
        if type(gf) == "table" then
            local auras = type(gf.auras) == "table" and gf.auras or nil
            if auras and M.PageDescriptor("gf_auras") then
                for _, lane in ipairs({ "buff", "debuff" }) do
                    local bl = type(auras[lane]) == "table" and type(auras[lane].blacklist) == "table" and auras[lane].blacklist.spells or nil
                    for _, idKey in ipairs(SortedKeys(bl)) do
                        if bl[idKey] then
                            Add("gf_auras", blacklistLabel, "gf_auras_blacklist",
                                "coreAuraList", kind .. ":" .. lane, idKey, "blacklist",
                                lane == "buff" and "Buffs" or "Debuffs", kind)
                        end
                    end
                end
            end
            if M.PageDescriptor("gf_indicators") then
                local cornerLabel = M.Tr and M.Tr("Corner indicators") or "Corner indicators"
                for _, slot in ipairs(CORNER_SLOTS) do
                    local cfg = gf["ciCustom" .. slot]
                    if type(cfg) == "table" and type(cfg.spells) == "string" and cfg.spells ~= "" then
                        for idText in cfg.spells:gmatch("%d+") do
                            Add("gf_indicators", cornerLabel, "gf_indicators_corners",
                                "coreAuraTarget", kind .. ":Corner indicators:" .. slot, idText, "corner indicator",
                                SAVED_SLOT_LABELS[slot], kind)
                        end
                    end
                end
            end
        end
    end
    Each(steps, saved, function(row) EmitSavedSpellID(emit, seen, unpack(row)) end)
end

local function EmitDynamicKnobRows(steps, emit)
    local client = MSUF.Client
    if not (client and client.SupportsPartyFrameDebuffFilter and M.PageDescriptor("gf_auras")) then return end
    local label = M.Tr and M.Tr("Hide debuffs Blizzard hides") or "Hide debuffs Blizzard hides"
    local section = M.Tr and M.Tr("Debuffs") or "Debuffs"
    Each(steps, GROUP_KINDS, function(kind)
        if SupportsGroup(kind) then
            local kw, kwSeen = {}, {}
            PushTranslated(kw, kwSeen, "Hide debuffs Blizzard hides")
            PushTranslated(kw, kwSeen, "Debuffs")
            PushText(kw, kwSeen, kind)
            PushText(kw, kwSeen, "blizzard hidden debuffs")
            PushText(kw, kwSeen, "party frame debuff filter")
            emit({
                pageKey = "gf_auras", kind = "toggle", label = label, section = section,
                controlId = "menu2.gf_auras.auras.group-workspace.lane.debuff.filters.hide-blizzard-hidden",
                settingKey = "gf_" .. kind .. ".auras.debuff.hideBlizzardHidden",
                prepareKind = "groupScope", prepareValue = kind,
                keywords = kw,
            })
        end
    end)
end

local function CoreSpellSteps(emit)
    local steps, seenIDs = {}, {}
    EmitSpellIndicatorRows(steps, emit, seenIDs)
    local a3 = MSUF.MSUF_Auras3
    if a3 then
        EmitCuratedSpellMap(steps, emit, a3.BigDefensiveData, "uf_player", "Defensive Buffs", "uf_player_defensives",
            { "defensive", "defensives", "big defensive", "defensive buffs", "group highlights", "cooldown", "buff" }, seenIDs)
        EmitCuratedSpellMap(steps, emit, a3.TargetDotData, "uf_target", "Dots on target", "uf_target_dots",
            { "dot", "dots", "dots on target", "debuff", "target", "aura" })
        EmitGroupHighlightsRows(steps, emit, seenIDs)
        EmitAuraPresetRows(steps, emit)
    end
    EmitSavedAuraRows(steps, emit)
    EmitDynamicKnobRows(steps, emit)
    return steps
end

-- The saved spells the current rows came from: saved table -> key -> value.
local recordedSpells, recordedCount, visitedCount, spellsMatch

local function VisitSpellSet(owner, visit)
    local spells = type(owner) == "table" and owner.spells
    if type(spells) ~= "table" then return end
    for idKey, on in pairs(spells) do
        if on then visit(spells, idKey, true) end
    end
end

local function VisitGroupSpells(gf, visit)
    local specs = type(gf.spellIndicators) == "table" and gf.spellIndicators.specs
    if type(specs) == "table" then
        for _, specCfg in pairs(specs) do
            if type(specCfg) == "table" then
                for auraName, entry in pairs(specCfg) do
                    if type(entry) == "table" and (entry.custom == true or tonumber(auraName)) then
                        visit(entry, "spells", entry.spells)
                    end
                end
            end
        end
    end
    if type(gf.auras) == "table" then
        VisitSpellSet(type(gf.auras.buff) == "table" and gf.auras.buff.blacklist, visit)
        VisitSpellSet(type(gf.auras.debuff) == "table" and gf.auras.debuff.blacklist, visit)
    end
    for _, slot in ipairs(CORNER_SLOTS) do
        local cfg = gf["ciCustom" .. slot]
        if type(cfg) == "table" then visit(cfg, "spells", cfg.spells) end
    end
end

local function VisitSavedSpells(visit)
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return end
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = db["gf_" .. kind]
        if type(gf) == "table" then VisitGroupSpells(gf, visit) end
    end
    for _, unitInfo in ipairs(UNIT_SCOPES) do
        local items = SavedContainers(db, unitInfo.page:sub(4))
        for idx = 1, items and 4 or 0 do
            local item = items[idx]
            if type(item) == "table" then visit(item, "spellIDs", item.spellIDs) end
        end
    end
    local perUnit = type(db.auras3) == "table" and db.auras3.perUnit
    if type(perUnit) ~= "table" then return end
    for _, pu in pairs(perUnit) do
        local blacklist = type(pu) == "table" and pu.blacklist
        if type(blacklist) == "table" then
            VisitSpellSet(EffectiveLane(blacklist, "buffs"), visit)
            VisitSpellSet(EffectiveLane(blacklist, "debuffs"), visit)
        end
    end
end

local function RecordSpell(list, key, value)
    local recorded = recordedSpells[list]
    if not recorded then
        recorded = {}
        recordedSpells[list] = recorded
    end
    recorded[key] = value
    recordedCount = recordedCount + 1
end

local function CompareSpell(list, key, value)
    local recorded = recordedSpells[list]
    visitedCount = visitedCount + 1
    if not recorded or recorded[key] ~= value then spellsMatch = false end
end

local function RecordSavedSpells()
    recordedSpells, recordedCount = setmetatable({}, { __mode = "k" }), 0
    VisitSavedSpells(RecordSpell)
end

-- Compared by content: a swapped spell or a move to the other list keeps every count.
local function CoreSpellContextChanged()
    if not recordedSpells then return false end
    visitedCount, spellsMatch = 0, true
    VisitSavedSpells(CompareSpell)
    if spellsMatch and visitedCount == recordedCount then return false end
    recordedSpells = nil
    return true
end

local function BeginCoreSpellRows()
    local rows, at, steps = {}, 1, nil
    return function(due)
        if not steps then
            RecordSavedSpells()
            steps = CoreSpellSteps(function(row) rows[#rows + 1] = row end)
        end
        while steps[at] do
            if not steps[at]() then at = at + 1 end
            if #rows >= 6 or due() then break end
        end
        local batch = rows
        rows = {}
        return batch, steps[at] == nil
    end
end

local function CollectCoreSpellRows()
    local rows = {}
    RecordSavedSpells()
    for _, step in ipairs(CoreSpellSteps(function(row) rows[#rows + 1] = row end)) do
        while step() do end
    end
    return rows
end

local function ResolveCoreSpellTarget(pageKey, target)
    if type(target) ~= "table" then return end
    local kind = target.prepareKind
    if kind ~= "groupSpellIndicator" and kind ~= "coreAuraTarget" and kind ~= "coreAuraList" then return end
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    local value = tostring(target.prepareValue or "")
    if kind == "groupSpellIndicator" then
        local scopeHint, specKey, auraName = value:match("^([^:]*):([^:]+):(.+)$")
        if not (specKey and auraName) then return false end
        local scope = (scopeHint ~= "" and scopeHint)
            or (M.GroupEditor and M.GroupEditor.CurrentScope and M.GroupEditor.CurrentScope())
            or M.gfScope or "party"
        if not SupportsGroup(scope) then scope = "party" end
        M.gfSpellInspectSpec = M.gfSpellInspectSpec or {}
        M.gfSpellInspectSpec[scope] = specKey
        if M.GroupPage then
            local siCfg = M.GroupPage.SpellIndicators and M.GroupPage.SpellIndicators(scope)
            if type(siCfg) == "table" and siCfg.spec == "multi" then
                M.gfSpellMultiSpecSelection = M.gfSpellMultiSpecSelection or {}
                M.gfSpellMultiSpecSelection[scope] = specKey
            end
            if M.GroupPage.SetCurrentSpellAura then
                M.GroupPage.SetCurrentSpellAura(scope, auraName, specKey)
            end
        end
        return "gf_auras", {
            pageKey = "gf_auras",
            controlId = "menu2.gf_auras.group.spell.tile.slot.1",
            prepareKind = "groupScope",
            prepareValue = scope,
            label = target.label,
            _msufSpellAura = auraName,
        }
    end
    if kind == "coreAuraList" then
        local scopeHint, lane = value:match("^([^:]+):([^:]+)$")
        if scopeHint then
            return pageKey, {
                pageKey = pageKey, prepareKind = "groupScope", prepareValue = scopeHint,
                label = target.label, _msufCoreAuraList = lane,
            }
        end
        return pageKey, { pageKey = pageKey, label = target.label, _msufCoreAuraList = value }
    end
    local scopeHint, partName, cornerSlot = value:match("^([^:]+):([^:]+):([^:]+)$")
    if scopeHint and partName then
        if cornerSlot and M.SetMenuStateValue then M.SetMenuStateValue("gfCornerSlotSelection", cornerSlot) end
        return pageKey, {
            pageKey = pageKey, prepareKind = "groupScope", prepareValue = scopeHint,
            label = target.label, _msufCoreAuraPart = partName,
        }
    end
    return pageKey, { pageKey = pageKey, label = target.label, _msufCoreAuraPart = value }
end

if M.RegisterSearchProvider then
    M.RegisterSearchProvider("MSUF_Core.Spells", CollectCoreSpellRows, CoreSpellContextChanged, BeginCoreSpellRows)
end
if M.RegisterSearchTargetResolver then
    M.RegisterSearchTargetResolver("core-spell-search", ResolveCoreSpellTarget)
end
