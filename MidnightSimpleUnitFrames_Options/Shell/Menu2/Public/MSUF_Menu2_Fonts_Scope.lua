local _, MSUF = ...
local M = MSUF.MSUF2
local W, T, GP, Parts = M.Widgets, M.Theme, M.GlobalPage, M.GlobalFontsParts
local UI = {}
Parts.List = UI
local ROW, HEADER, PAD = 46, 26, 10
local floor, max, min = math.floor, math.max, math.min
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_Menu2_Fonts_Scope.lua")
local Tr = M.Tr
local providers, providerRevision = {}, 0

-- Like the outline overview, the host knows only the provider protocol. Nothing here loads a Suite module.
function M.RegisterFontOverviewProvider(id, collect)
    if providers[id] == collect then return end
    providers[id] = collect
    providerRevision = providerRevision + 1
end

function UI.Label(parent, text, x, y, width, color)
    local fs = T.Font(parent, "GameFontHighlightSmall", text or "", color or T.colors.text, "control")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
-- Sample strings belong to the preview painter. Menu fonts and translations must leave their contents intact.
function UI.Sample(parent, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
-- A popup or drag can outlive a profile, a recycled slot or its owning row.
function UI.BeginEdit(control, row)
    control.editTarget = row
    control.editProfile = MSUF.ProfileRuntime.Identity()
    control.editGuard = row.guard and row:guard()
end
function UI.CurrentEdit(control, row)
    return control.editTarget == row and MSUF.ProfileRuntime.IsCurrentIdentity(control.editProfile)
        and (not control.editGuard or control.editGuard())
end
function UI.EndEdit(control)
    control.editTarget, control.editProfile, control.editGuard, control.pending = nil, nil, nil, nil
end
function UI.Button(parent, text, width, height, fn)
    local b = T.Button(parent, text, width, height or 24, { history = false, noSearch = true, tab = true })
    b:SetScript("OnClick", fn)
    return b
end
local function Position(frame, parent, x, y, w)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if w then frame:SetWidth(w) end
end
UI.Position = Position

local function CoreTarget(ui, scope, text)
    local group = GP.IsGFScope(scope) and "Group Frames" or scope == "nameplates" and "Nameplates" or "Unit Frames"
    local item = { id = scope, scope = scope, label = Tr(text), group = Tr(group), names = true,
        invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope) }
    if scope == "shared" then
        item.label = Tr("Global Font")
        ui.global = item
    else
        ui.items[#ui.items + 1] = item
    end
    return item
end

local function MenuFont(rows)
    local item = { id = "menu.font", label = Tr("Menu font"), group = Tr("Interface"), values = GP.MenuFontValues }
    function item.read(row, global)
        row.value = GP.MenuFontKeyGet()
        row.custom = row.value ~= "GLOBAL"
        row.face = row.value == "GLOBAL" and global or row.value
        row.source = row.value == "" and Tr("Blizzard default") or row.custom and Tr("Menu font") or Tr("Global Font")
        row.enabled = true
    end
    function item.set(_, v)
        M.RunWithHistory(Tr("Menu font"), "menu:font", function()
            GP.MenuFontKeySet(v)
            T.RefreshMenuFonts()
        end)
    end
    rows[#rows + 1] = item
end

-- Timer text has a separate owner. Reading the list must not initialize a dormant Swing Timer profile.
local Timer = {}
Timer.__index = Timer
local function ReadTimer(row, key)
    if not row.hand then return row.api.Get(row.kind, key) end
    local config = M.EnsureDB().swingTimers
    local bar = config and config[row.kind]
    local value = bar and bar[key]
    if value == nil then return row.api.Default(row.kind, key) end
    return value
end
local function TimerWrite(row, key, value)
    if not row.enabled or M.BlockCombatAction() then return end
    M.RunWithHistory(row.label, "menu:font:" .. row.id .. "." .. key, function()
        row.api.Set(row.kind, key, value)
        if not row.hand then M.TimerBarPreview.Refresh() end
    end)
end
function Timer:read(global)
    self.value = ReadTimer(self, self.key) or ""
    self.face = self.value == "" and global or self.value
    self.size = ReadTimer(self, self.sizeKey)
    self.custom = self.value ~= "" or self.size ~= self.api.Default(self.kind, self.sizeKey)
    self.enabled = self.api.IsAvailable(self.kind) == true
    self.source = self.value ~= "" and Tr("Custom font") or Tr(self.hand and "Global Font" or "Use castbar font")
    self.reason = not self.enabled and Tr("Unavailable with the current settings.") or nil
    if self.hand then
        self.flags = ReadTimer(self, "outline")
        self.r, self.g, self.b = unpack(ReadTimer(self, "textColor"))
        self.hasColors = self.enabled
        local color = self.api.Default(self.kind, "textColor")
        self.custom = self.custom or self.flags ~= self.api.Default(self.kind, "outline")
            or self.r ~= color[1] or self.g ~= color[2] or self.b ~= color[3]
    else
        local g = GP.G()
        local key = g.castbarPlayerTimeFont
        if self.value == "" and key and key ~= "" and key ~= "GLOBAL" then self.face = key end
        self.custom = self.custom or ReadTimer(self, "timeFormat") ~= self.api.Default(self.kind, "timeFormat")
        if self.size == 0 then self.size = MSUF.Castbars.Visuals.ResolveTimeTextFontSize(g, "castbarPlayer") end
    end
end
function Timer:values()
    if self.hand then return GP.FontValues(true) end
    return M.TimerBarPreview.TimeFontItems()
end
function Timer:set(v) TimerWrite(self, self.key, v) end
function Timer:colors()
    return { {
        label = Tr("Text color"),
        get = function() return unpack(ReadTimer(self, "textColor")) end,
        set = function(r, g, b) self.api.Set(self.kind, "textColor", { r, g, b }) end,
    } }
end
local function TimerField(row, key, label, values)
    return {
        label = Tr(label), kind = values and "dropdown" or "slider", values = values,
        min = row.hand and 6 or 0, max = row.hand and 72 or 48, step = 1,
        enabled = function() return row.enabled end,
        get = function() return ReadTimer(row, key) end,
        set = function(v) TimerWrite(row, key, v) end,
    }
end
function Timer:fields()
    local fields = { TimerField(self, self.sizeKey, "Font size") }
    if self.hand then
        fields[2] = TimerField(self, "outline", "Outline",
            M.ValueTextList("", "None", "OUTLINE", "Outline", "THICKOUTLINE", "Thick outline"))
    else
        fields[2] = TimerField(self, "timeFormat", "Timer time format", M.TimerBarPreview.TIME_FORMATS)
    end
    return fields
end
local function TimerTexts(rows)
    local bars, swing = MSUF.TimerBars, MSUF.SwingTimer
    if bars then
        for _, k in ipairs(bars.Order) do
            rows[#rows + 1] = setmetatable({ id = "timers." .. k, kind = k, key = "timeFont", sizeKey = "timeSize",
                api = bars, group = Tr("Castbar timers"), label = Tr(bars.Labels[k]), example = "0:42" }, Timer)
        end
    end
    if not (MSUF.Client.IsForever and swing) then return end
    local labels = { main = "Main hand", off = "Off hand", ranged = "Ranged" }
    for _, k in ipairs({ "main", "off", "ranged" }) do
        rows[#rows + 1] = setmetatable({ id = "swing." .. k, kind = k, key = "font", sizeKey = "fontSize",
            hand = true, api = swing, group = Tr("Swing Timers"), label = Tr(labels[k]), example = "1.4s" }, Timer)
    end
end

local function Collect(ui)
    local scopes = Parts.FontScopeValues()
    ui.scopes = scopes
    for _, entry in ipairs(scopes) do
        local row = CoreTarget(ui, entry.value, entry.text)
        if entry.value == "nameplates" then ui.plate = row end
        if entry.value == "gf_raid" and MSUF.Client.SupportsGroupKind("mythicraid") then
            CoreTarget(ui, "gf_mythicraid", "Mythic Raid")
        end
    end
    TimerTexts(ui.items)
    MenuFont(ui.items)
    ui.catalogChecks = {}
    for id, collect in pairs(providers) do ui.catalogChecks[id] = collect(ui.items, ui.plate) end
    local groups = { { value = "", text = Tr("All modules") } }
    local rank = {}
    ui.byId = { shared = ui.global }
    for i, item in ipairs(ui.items) do
        if not rank[item.group] then
            rank[item.group] = #groups
            groups[#groups + 1] = { value = item.group, text = item.group, translate = false }
        end
        item.rank, item.index = rank[item.group], i
        item.words = (item.group .. " " .. item.label .. " " .. item.id .. " " .. (item.search or "")):lower()
        ui.byId[item.id] = item
    end
    ui.groups, ui.revision = groups, providerRevision
end

local function RefreshMedia(ui)
    local values = GP.FontValues(false)
    if ui.fontCount ~= #values or ui.firstFont ~= values[1] then
        local media = {}
        for _, v in ipairs(values) do media[v.value] = v end
        ui.media, ui.fontCount, ui.firstFont = media, #values, values[1]
    end
end

local function UpdateRow(ui, row)
    if row.scope then
        row.invoke(UI.ReadCore, row, ui)
    else
        row:read(ui.global.face, ui.byId.nameplates)
    end
    local token, resolved = ui.media[row.face]
    if not token and row.mod and row.face and row.face ~= "" and not row.caption then
        resolved = Parts.Core.MSUF_ResolveFontKeyPath(row.face)
        token = resolved and ui.media[resolved]
    end
    row.fontText = row.caption or token and token.text or row.face and row.face:match("[^\\/:]+$") or Tr("Blizzard default")
    row.fontPath = row.path or token and token.fontPath or resolved
    if row.mod and row.face and row.face ~= "" and not token and not row.caption and not resolved then
        row.fontText = M.Format(Tr("Unavailable font: %s"), row.fontText)
        row.fontPath = ui.global.fontPath
    end
end

local nameTerms = ("truncate shorten names short names names too long max characters initials ellipsis "
    .. Tr("Name Shortening") .. " " .. Tr("Max name length")):lower()
local function Match(ui, item)
    if item.unavailable then return false end
    if ui.group ~= "" and ui.group ~= item.group then return false end
    if ui.names and not item.names then return false end
    if ui.query == "" then return true end
    local saved = ui.media[item.value]
    if not saved and item.mod and item.value and item.value ~= "" and item.value ~= item.face then
        saved = ui.media[Parts.Core.MSUF_ResolveFontKeyPath(item.value)]
    end
    local font = (item.fontText .. " " .. (item.source or "") .. " " .. (item.value or "")
        .. " " .. (saved and saved.text or "") .. " " .. (item.names and nameTerms or "")):lower()
    for word in ui.query:gmatch("%S+") do
        if not item.words:find(word, 1, true) and not font:find(word, 1, true) then return false end
    end
    return true
end
local function ByModule(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.index < b.index
end
local function ByName(a, b)
    if a.label ~= b.label then return a.label < b.label end
    if a.group ~= b.group then return a.group < b.group end
    return a.id < b.id
end

-- Real entries are lightweight descriptions. Only the visible slice owns frames.
local function Reindex(ui)
    local visible, count, owned = ui.visible, 0, 0
    local anyFrame
    for _, item in ipairs(ui.items) do
        item.top = nil
        if item.scope and item.custom then anyFrame = true end
        if Match(ui, item) then
            if item.custom then owned = owned + 1 end
            if not ui.only or item.custom or ui.retained == item then
                count = count + 1
                visible[count] = item
            end
        end
    end
    for i = #visible, count + 1, -1 do visible[i] = nil end
    table.sort(visible, ui.alpha and ByName or ByModule)
    ui.onlyButton:SetText(Tr("Overrides") .. "  " .. owned, true)
    ui.onlyButton:SetActive(ui.only)
    ui.namesButton:SetActive(ui.names)
    ui.reset:SetShown(anyFrame and ui.only or false)
    ui.clear:SetShown(ui.only or ui.names or ui.group ~= "" or ui.query ~= "")
    if not visible[1] then ui.selected = nil end
end

local function OpenColors(view)
    local item = view.item
    if not item or not item.hasColors or M.BlockCombatAction() then return end
    local targets = item.scope and item.invoke(UI.CoreColors, item) or item:colors()
    if targets and #targets > 0 then
        W.OpenContextColors(view.dots, { title = item.label, historySource = "menu:fonts:" .. item.id,
            maxTargets = #targets }, targets, function() M.RequestRefresh(view.ui.ctx, "font-colors") end)
    end
end
local function Pick(view, value)
    local row = view.item
    local valid = row and UI.CurrentEdit(view.drop, row)
    UI.EndEdit(view.drop)
    if not valid or not row.enabled or M.BlockCombatAction() then return end
    if row.scope then
        row.invoke(UI.WriteFamily, row, value)
    else
        row:set(value)
    end
    if not row.mod then M.RequestRefresh(view.ui.ctx, "font-selection") end
end
local function FieldValues(view)
    local row = view.item
    if not row then return {} end
    if row.scope then return GP.FontValues(false) end
    return row:values()
end
local function BuildView(ui, parent)
    local view = { ui = ui }
    local b = UI.Button(parent, "", 200, ROW - 2, function() UI.Select(ui, view.item) end)
    view.frame = b
    view.title = UI.Label(b, "", 26, -8, 200)
    view.sub = UI.Label(b, "", 26, -25, 200, T.colors.muted)
    view.arrow = UI.Label(b, "", 8, -14, 14, T.colors.muted)
    view.example = UI.Sample(b, 0, -13, 160)
    view.example:SetHeight(22)
    local drop = W.Dropdown(b, "", function() return FieldValues(view) end, 200, { searchable = true })
    drop._msuf2Title:Hide()
    drop:SetOnValueChanged(function(v) Pick(view, v) end)
    view.drop = drop
    drop:HookScript("OnClick", function(self)
        if W.IsDropdownOpen(self) and view.item then UI.BeginEdit(self, view.item) else UI.EndEdit(self) end
    end)
    drop:HookScript("OnHide", UI.EndEdit)
    W.BindDropdownPreview(drop, function(value)
        local row = view.item
        if not row then return end
        local token = ui.media[value]
        row.previewPath = token and token.fontPath
        UI.PaintExample(view.example, row)
        row.previewPath = nil
    end)
    view.link = UI.Button(b, "", 200, 26, function() UI.Select(ui, ui.global, true) end)
    if M.AddTooltip then M.AddTooltip(view.link, "Global Font", "Set in All frames. Every frame uses the same font.") end
    local dots = UI.Button(b, "", 34, 22, function() OpenColors(view) end)
    dots:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    W.StyleColorActionButton(dots)
    if W.SetControlDisabledReason then
        W.SetControlDisabledReason(dots, function()
            if view.item and not view.item.hasColors then return Tr("No editable colors for the current text style.") end
        end)
    end
    view.dots = dots
    view.undo = UI.Button(b, "Undo", 72, 23, function()
        if M.BlockCombatAction() or not ui.undoStep or ui.retained ~= view.item
            or ui.undoStep ~= M.historyUndo[#M.historyUndo] then return end
        M.Undo()
        UI.Refresh(ui)
    end)
    return view
end

local function PaintView(ui, v, item, top)
    local w, col, field = ui.width, ui.col, ui.field
    local selected = ui.selected == item
    if v.item ~= item then
        v.drop:Hide()
        v.drop._msuf2FieldItem, v.drop._msuf2EmptyChoice = nil, nil
    end
    v.item = item
    Position(v.frame, v.frame:GetParent(), 0, top, w)
    v.frame:SetActive(selected)
    v.arrow:SetText(selected and "-" or "+")
    v.title:SetWidth(col - 32)
    T.SetTranslatedText(v.title, item.label .. (item.custom and "  |cffffb252*|r" or ""))
    v.sub:SetWidth(col - 32)
    local retained = ui.retained == item
    local source = retained and Tr("Uses global settings") or item.reason or item.source or ""
    if ui.alpha and item ~= ui.global then source = item.group .. "  /  " .. source end
    T.SetTranslatedText(v.sub, source)
    local linked = item.scope and item.scope ~= "shared" and item.scope ~= "nameplates"
    local btn = linked and v.link or v.drop
    v.link:SetShown(linked or false)
    v.drop:SetShown(not linked)
    Position(btn, v.frame, col, 9, field)
    btn:SetText(item.fontText, true)
    if not linked then
        btn.value = item.value
        W.SetControlEnabled(btn, item.enabled)
    end
    Position(v.example, v.frame, col + field + 16, 11, max(32, w - col - field - 72))
    v.example:SetShown(not retained)
    v.undo:SetShown(retained)
    if retained then Position(v.undo, v.frame, col + field + 16, 11) else UI.PaintExample(v.example, item) end
    W.SetControlEnabled(v.dots, item.hasColors == true)
    v.frame:Show()
end

local function Header(ui, idx, group, y)
    local h = ui.headers[idx]
    if not h then
        h = T.Panel(ui.child, nil, T.colors.panel2, T.colors.borderSoft, "card")
        h:SetHeight(HEADER - 1)
        h.name = UI.Label(h, "", PAD, -6, 250, T.colors.muted)
        ui.headers[idx] = h
    end
    Position(h, ui.child, 0, y, ui.width)
    T.SetTranslatedText(h.name, group)
    h:Show()
end
local function Paint(ui)
    if ui.layout then return end
    local top = ui.scroll:GetVerticalScroll() or 0
    local bottom = top + ui.height
    local n, headers = 0, 0
    for _, item in ipairs(ui.visible) do
        local y = item.top
        if not y or y > bottom + HEADER then break end
        if item.header and y > top then
            headers = headers + 1
            Header(ui, headers, item.group, y - HEADER)
        end
        if y + ROW > top and y < bottom then
            n = n + 1
            local view = ui.pool[n]
            if not view then view = BuildView(ui, ui.child) ui.pool[n] = view end
            if view.item ~= item or view.dirty or view.top ~= y then
                PaintView(ui, view, item, y)
                view.top, view.dirty = y, nil
            end
        end
    end
    for i = n + 1, #ui.pool do ui.pool[i].frame:Hide() ui.pool[i].item = nil end
    for i = headers + 1, #ui.headers do ui.headers[i]:Hide() end
end

local function PlaceList(ui, focus)
    ui.layout = true
    local selected, pos, prior = ui.selected, 0
    if selected and selected ~= ui.global then
        local found
        for _, row in ipairs(ui.visible) do if row == selected then found = true break end end
        if not found then ui.selected, selected = nil, nil end
    end
    ui.empty:SetShown(not selected and not ui.visible[1])
    local size = UI.LayoutDetails(ui, selected) or 0
    if selected == ui.global then pos = size end
    for _, item in ipairs(ui.visible) do
        item.header = not ui.alpha and prior ~= item.group
        if item.header then pos = pos + HEADER end
        item.top, prior = pos, item.group
        pos = pos + ROW
        if selected == item then
            Position(ui.details, ui.child, 0, pos, ui.width)
            pos = pos + size
        end
    end
    if selected == ui.global then Position(ui.details, ui.child, 0, 0, ui.width) end
    ui.child:SetSize(ui.width, max(1, pos))
    local offset = ui.scroll:GetVerticalScroll() or 0
    if focus then offset = selected and selected.top or 0 end
    ui.scroll:SetVerticalScroll(max(0, min(offset, pos - ui.height)))
    ui.layout = nil
    for _, view in ipairs(ui.pool) do view.dirty = true end
    PaintView(ui, ui.pin, ui.global, 73)
    Paint(ui)
end
local function CatalogChanged(ui)
    if ui.revision ~= providerRevision then return true end
    for _, changed in pairs(ui.catalogChecks) do if changed() then return true end end
end
function UI.Refresh(ui, focus)
    if ui.layout or ui.refreshing then return end
    ui.refreshing = true
    local previous = ui.only and ui.selected and ui.selected.custom and ui.selected
    if CatalogChanged(ui) then
        local selected, scope = ui.selected, ui.scope.scope
        ui.items, ui.plate, ui.retained = {}, nil, nil
        Collect(ui)
        ui.module.values = ui.groups
        ui.scope = ui.byId[scope] or ui.global
        ui.selected = selected and ui.byId[selected.id]
    end
    RefreshMedia(ui)
    UpdateRow(ui, ui.global)
    for _, row in ipairs(ui.items) do UpdateRow(ui, row) end
    local undo = M.historyUndo
    local last = undo and undo[#undo]
    -- Only a new edit can offer inline Undo. Toolbar Undo exposes an older entry.
    if previous and not previous.custom and last and last ~= ui.historyStep
        and (not ui.historyStep or undo[#undo - 1] == ui.historyStep) then
        ui.retained, ui.undoStep = previous, last
    end
    if ui.retained and (ui.selected ~= ui.retained or ui.retained.custom or last ~= ui.undoStep) then
        ui.retained, ui.undoStep = nil, nil
    end
    ui.historyStep = last
    Reindex(ui)
    PlaceList(ui, focus)
    ui.refreshing = nil
end
function UI.Select(ui, item, force)
    if not item or M.BlockCombatAction() then return end
    local nextItem = (ui.selected ~= item or force) and item or nil
    if ui.selected ~= nextItem then
        W.CloseDropdown()
        ui.pendingLength = nil
        if ui.flush then ui.flush() end
    end
    ui.selected = nextItem
    if ui.retained and nextItem ~= ui.retained then ui.retained = nil Reindex(ui) end
    if nextItem and nextItem.prepare then
        nextItem:prepare()
        UpdateRow(ui, nextItem)
    end
    if nextItem and nextItem.scope then
        ui.scope = nextItem
        GP.G()._fontScopeKey = nextItem.scope == "gf_mythicraid" and "gf_raid" or nextItem.scope
    end
    PlaceList(ui, nextItem ~= nil)
end

local function Filter(ui)
    ui.retained = nil
    Reindex(ui)
    PlaceList(ui, true)
end
function UI.Clear(ui)
    ui.group, ui.query, ui.only, ui.names = "", "", false, false
    ui.module:SetValue("")
    ui.search:SetText("")
    Filter(ui)
end
local function ResetStyles(ui)
    if M.BlockCombatAction() then return end
    M.ConfirmEditorReset("MSUF2_RESET_FONT_STYLES", {
        text = Tr("Reset all frame text styles, including hidden results? Other Suite settings stay unchanged."),
        onAccept = function()
            M.RunWithHistory(Tr("Reset font styles"), "menu:font-reset", function()
                Parts.ResetFontOverrides(ui.ctx, ui.scopes)
            end)
        end,
    })
end

local function Toolbar(ui)
    local p, ctx = ui.panel, ui.ctx
    local search = W.TextInput(p, "", 230)
    search._msuf2Title:Hide()
    search:SetMaxLetters(80)
    ui.search = search
    local hint = UI.Label(search, "Search text, module or font", 8, -6, 215, T.colors.muted)
    ui.hint = hint
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        text = text:lower():match("^%s*(.-)%s*$")
        if ui.query == text then return end
        ui.query = text
        Filter(ui)
    end)
    local group = W.Dropdown(p, "All modules", ui.groups, 148, { searchable = true })
    group._msuf2Title:Hide()
    group:SetValue("")
    group:SetOnValueChanged(function(v)
        ui.group = v
        group:SetValue(v)
        Filter(ui)
    end)
    ui.module = group
    ui.namesButton = UI.Button(p, "Name Shortening", 132, 26, function()
        ui.names = not ui.names
        Filter(ui)
    end)
    ui.onlyButton = UI.Button(p, "Overrides", 112, 26, function()
        ui.only = not ui.only
        Filter(ui)
    end)
    ui.sort = UI.Button(p, "A - Z", 70, 26, function(self)
        ui.alpha = not ui.alpha
        self:SetActive(ui.alpha)
        Filter(ui)
    end)
    ui.clear = UI.Button(p, "Clear", 64, 20, function() UI.Clear(ui) end)
    ui.reset = UI.Button(p, "Reset font styles", 148, 20, function() ResetStyles(ui) end)
    GP.RegisterControl(ui.reset, Parts.Meta("scope.overrides.reset", "action"), "Reset font styles", "button")
    GP.RegisterControl(group, Parts.Meta("scope.selector", "ephemeral"), "Editing:", "dropdown", ui.groups)
    ui.caption = UI.Label(p, "Text", 26, -48, 120, T.colors.muted)
    ui.faceTitle = UI.Label(p, "Font", 160, -48, 120, T.colors.muted)
    ui.previewTitle = UI.Label(p, "Preview", 350, -48, 104, T.colors.muted)
    ui.empty = UI.Label(p, "No results", PAD, -140, 280, T.colors.muted)
    ui.pin = BuildView(ui, p)
    GP.RegisterControl(ui.pin.drop, Parts.Meta("font.family", nil, { settingKey = "general.fontKey" }),
        "Font", "dropdown", Parts.Rows.family.values)
    if M.AddControlTooltip then
        M.AddControlTooltip(ui.pin.drop, "Font", Parts.Rows.family.help, { hook = true })
    end
    local function ShowAll()
        if not (ui.only or ui.names or ui.query ~= "" or ui.group ~= "") then return end
        UI.Clear(ui)
    end
    M.SetSearchTargetPrepare(ui.reset, function()
        ShowAll()
        ui.only = true
        Filter(ui)
        return ui.reset
    end)
    M.SetSearchTargetPrepare(group, function() ShowAll() return group end)
    M.SetSearchTargetPrepare(ui.pin.drop, function() return ui.pin.drop end)
end
local function Fit(ui)
    local w = max(540, ui.ctx.width - 22)
    local view = M.scrollFrame and M.scrollFrame:GetHeight() or 0
    local h = max(370, (view > 0 and view or 710) - 48)
    if ui.width == w and ui.height == h - 129 then return end
    ui.width, ui.height = w, h - 129
    ui.panel:SetSize(w + 22, h)
    ui.builder.y = -h - 20
    ui.ctx:SetContentHeight(h + 36)
    ui.col, ui.field = floor(w * 0.32), floor(w * 0.275)
    local groupWidth = min(210, floor(w * 0.2))
    local namesWidth = w < 700 and 116 or 148
    local sortWidth = w < 700 and 54 or 74
    local ownWidth = w < 700 and 100 or 128
    local x = w - groupWidth - namesWidth - ownWidth - sortWidth - 24
    ui.search:SetSize(x - PAD, 26)
    ui.hint:SetWidth(x - PAD - 12)
    Position(ui.search, ui.panel, PAD, 9)
    Position(ui.module, ui.panel, x + 6, 9, groupWidth)
    x = x + groupWidth + 12
    Position(ui.namesButton, ui.panel, x, 9, namesWidth)
    Position(ui.onlyButton, ui.panel, x + namesWidth + 6, 9, ownWidth)
    Position(ui.sort, ui.panel, w - sortWidth, 9, sortWidth)
    Position(ui.faceTitle, ui.panel, ui.col, 48)
    Position(ui.previewTitle, ui.panel, ui.col + ui.field + 16, 48, 72)
    Position(ui.clear, ui.panel, w - 64, 44)
    Position(ui.reset, ui.panel, w - 218, 44)
    ui.previewTitle:SetShown(w >= 760)
    if ui.ready then PlaceList(ui) end
end

function UI.Build(ctx)
    local builder = W.PageBuilder(ctx)
    local panel = builder:Section("", 640)
    panel.title:Hide()
    local ui = { panel = panel, builder = builder, ctx = ctx, pool = {}, headers = {}, items = {}, visible = {},
        query = "", group = "", names = false, only = false, alpha = false }
    if ctx.entry then
        ctx.entry.fontList = ui
        local nav = M.PageNavigation(ctx.entry)
        function nav:Capture()
            return { selected = ui.selected and ui.selected.id, scope = ui.scope.id,
                query = ui.search:GetText(), group = ui.group, names = ui.names, only = ui.only, alpha = ui.alpha },
                ui.scroll:GetVerticalScroll()
        end
        function nav:Restore(state, offset)
            ui.group, ui.names, ui.only, ui.alpha = state.group, state.names, state.only, state.alpha
            ui.scope = ui.byId[state.scope] or ui.global
            GP.G()._fontScopeKey = ui.scope.id == "gf_mythicraid" and "gf_raid" or ui.scope.id
            ui.query = state.query:lower():match("^%s*(.-)%s*$")
            ui.search:SetText(state.query)
            ui.module:SetValue(state.group)
            ui.sort:SetActive(state.alpha)
            ui.selected, ui.retained = ui.byId[state.selected], nil
            UI.Refresh(ui)
            ui.scroll:SetVerticalScroll(min(offset or 0, max(0, ui.child:GetHeight() - ui.height)))
            Paint(ui)
        end
    end
    Collect(ui)
    local requested = GP.CurrentFontScope()
    ui.scope = ui.byId[requested] or ui.global
    if ui.scope ~= ui.global then ui.selected = ui.scope end
    ui.scroll, ui.child = M.EditorShellPanels.ScrollPanel(panel, 121)
    ui.details = T.Panel(ui.child, nil, T.colors.panel, T.colors.border, "card")
    ui.details:Hide()
    Toolbar(ui)
    Fit(ui)
    UI.BuildDetails(ui)
    ui.ready = true
    ui.scroll:HookScript("OnVerticalScroll", function() Paint(ui) end)
    local function Refresh()
        local key = GP.CurrentFontScope()
        if key ~= ui.scope.scope and not (key == "gf_raid" and ui.scope.scope == "gf_mythicraid") then
            ui.scope = ui.byId[key] or ui.global
            ui.selected = ui.scope
            UI.Clear(ui)
        end
        UI.Refresh(ui)
    end
    M.TrackRefresh(ctx, Refresh)
    if ctx.AddResizeCallback then ctx:AddResizeCallback(function() Fit(ui) end) end
    panel:HookScript("OnShow", function() Fit(ui) end)
    panel:HookScript("OnHide", function()
        ui.search:ClearFocus()
        ui.input:ClearFocus()
        ui.pendingLength = nil
        ui.flush()
    end)
    UI.Refresh(ui, true)
end
