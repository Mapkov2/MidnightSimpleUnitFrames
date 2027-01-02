local _, MSUF = ...
local M = MSUF.MSUF2
local W, T, GP, Parts = M.Widgets, M.Theme, M.GlobalPage, M.GlobalFontsParts
local UI = {}
Parts.List = UI
UI.LinkIcon = T.linkedTextIcon
local ROW, HEADER, PAD = 40, 32, 10
UI.rowHeight = ROW
local floor, max, min = math.floor, math.max, math.min
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_Menu2_Fonts_Scope.lua")
local Tr, FoldText = M.Tr, M.Search.Text.FoldSearchCase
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
    local group = (scope == "grouptext" or GP.IsGFScope(scope)) and "Group Frames" or scope == "nameplates" and "Nameplates" or "Unit Frames"
    local item = { id = scope, scope = scope, label = Tr(text), group = Tr(group), names = true,
        invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope) }
    if GP.FontCategories[scope] then
        item.category, item.names = true, false
    elseif GP.IsFrameScope(scope) then
        item.parentId = GP.IsGFScope(scope) and "grouptext" or "unittext"
    end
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
        row.ownFace = row.custom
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
local function TimerWrite(row, key, value, renderer)
    if not row.enabled or M.BlockCombatAction() then return end
    M.RunWithHistory(row.label, "menu:font:" .. row.id .. "." .. key, function()
        if renderer and not row.api.Store(row.kind, row.styleKeys[2], renderer) then return end
        row.api.Set(row.kind, key, value)
        if not row.hand then M.TimerBarPreview.Refresh() end
    end)
end
local timerKeys = { "timeOutline", "timeRendering", "timeShadow", "timeShadowOpacity", "timeShadowDistance" }
local swingKeys = { "outline", "rendering", "shadow", "shadowOpacity", "shadowDistance" }
local styleLabels = { "Outline", "Rendering", "Text shadow", "Shadow opacity (%)", "Shadow distance" }
local styleChoices = { "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }
function Timer:sample()
    self.flags, self.shadow, self.shadowAlpha, self.distance, self.r, self.g, self.b, self.alpha = self.api.ResolveTextStyle(self.kind)
end
function Timer:read(global)
    self.value = ReadTimer(self, self.key) or ""
    self.linked = not self.hand and not self.api.TextOwn(self.kind)
    self.face = self.value == "" and global or self.value
    self.size = ReadTimer(self, self.sizeKey)
    self.ownFace, self.ownStyle = not self.linked and self.value ~= "", self.size ~= self.api.Default(self.kind, self.sizeKey)
    self.enabled = self.api.IsAvailable(self.kind) == true
    self.source = Tr(self.linked and "Castbar timer text" or self.ownFace and "Custom font" or "Global Font")
    self.reason = not self.enabled and Tr("Unavailable with the current settings.") or nil
    self.hasColors = self.enabled
    self.styleKeys = self.hand and swingKeys or timerKeys
    if not self.linked then
        for _, key in ipairs(self.styleKeys) do
            if ReadTimer(self, key) ~= self.api.Default(self.kind, key) then self.ownStyle = true break end
        end
    end
    if self.hand then
        local color, own = self.api.Default(self.kind, "textColor"), ReadTimer(self, "textColor")
        self.ownColors = own[1] ~= color[1] or own[2] ~= color[2] or own[3] ~= color[3]
    else
        self.ownColors = type(ReadTimer(self, "timeColor")) == "table"
        local g = GP.G()
        self.ownStyle = self.ownStyle or ReadTimer(self, "timeFormat") ~= self.api.Default(self.kind, "timeFormat")
        if self.size == 0 then self.size = MSUF.Castbars.Visuals.ResolveTimeTextFontSize(g, "castbarPlayer") end
    end
    self.custom = not self.hand and not self.linked or self.ownFace or self.ownStyle or self.ownColors or false
end
function Timer:savedValue()
    local timers = GP.G().castbarTimers
    local record = type(timers) == "table" and timers[self.kind]
    return type(record) == "table" and record[self.key] or ""
end
function Timer:values()
    if self.hand then return GP.FontValues(true) end
    return M.TimerBarPreview.TimeFontItems()
end
function Timer:set(v) TimerWrite(self, self.key, v) end
function Timer:colors()
    local key = self.hand and "textColor" or "timeColor"
    local function Write(v)
        self.api.Set(self.kind, key, v)
        if not self.hand then M.TimerBarPreview.Refresh() end
    end
    return { {
        label = Tr("Text color"),
        get = function()
            local _, _, _, _, r, g, b = self.api.ResolveTextStyle(self.kind)
            return r, g, b
        end,
        set = function(r, g, b) Write({ r, g, b }) end,
        captureState = function() return ReadTimer(self, key) end,
        restoreState = Write,
    } }
end
local function TimerField(row, key, label, values)
    return {
        id = row.id .. "." .. key,
        label = Tr(label), kind = values and "dropdown" or "slider", values = values,
        min = row.hand and 6 or 0, max = row.hand and 72 or 48, step = 1,
        enabled = function() return row.enabled end,
        get = function() return ReadTimer(row, key) end,
        set = function(v) TimerWrite(row, key, v) end,
    }
end
function Timer:fields()
    local fields = { TimerField(self, self.sizeKey, "Font size") }
    local specs = M.EditorSpecs
    if not self.hand then
        fields.owner = specs.LinkedTextOwner(self, "Castbar timer text",
            function() return self.api.TextOwn(self.kind) end,
            function(custom) self.api.SetTextOwn(self.kind, custom) M.TimerBarPreview.Refresh() end)
    end
    local flags, shadow = self.api.ResolveTextStyle(self.kind)
    local slug = flags and flags:find("SLUG", 1, true) ~= nil
    for i, key in ipairs(self.styleKeys) do
        if i <= 3 or shadow and not slug then
            local values = i ~= 3 and specs.CastbarTextChoices(styleChoices[i], not self.hand, false)
            local field = TimerField(self, key, styleLabels[i], values)
            if i == 3 then
                field.kind = "toggle"
                field.get = function()
                    local mode, active = self.api.ResolveTextStyle(self.kind)
                    return active == true and not (mode and mode:find("SLUG", 1, true))
                end
            elseif i == 1 and slug then
                field.get = function()
                    local value = ReadTimer(self, key)
                    return value == "THICKOUTLINE" and "OUTLINE" or value
                end
            end
            if i == 1 or i == 3 then
                field.chooseRendering = true
                field.set = function(v, anchor)
                    local function Slug()
                        local mode = self.api.ResolveTextStyle(self.kind)
                        return mode and mode:find("SLUG", 1, true)
                    end
                    if (v == true or v == "THICKOUTLINE") and Slug() then
                        W.ChooseShadowRendering(anchor, function(mode)
                            if Slug() then TimerWrite(self, key, v, mode) end
                        end)
                    else TimerWrite(self, key, v) end
                end
            end
            fields[#fields + 1] = field
        end
    end
    if not self.hand then fields[#fields + 1] = TimerField(self, "timeFormat", "Timer time format", M.TimerBarPreview.TIME_FORMATS) end
    return fields
end
local function TimerTexts(rows)
    local bars, swing = MSUF.TimerBars, MSUF.SwingTimer
    if bars then
        M.EditorSpecs.AddCastTextFamily(rows, "timers.shared", "Castbar timer text", "Castbar timers", "castbarTimerText", "0:42")
        for _, k in ipairs(bars.Order) do
            rows[#rows + 1] = setmetatable({ id = "timers." .. k, parentId = "timers.shared", kind = k, key = "timeFont", sizeKey = "timeSize",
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
    CoreTarget(ui, "unittext", "Text")
    CoreTarget(ui, "grouptext", "Text")
    for _, entry in ipairs(scopes) do
        local row = CoreTarget(ui, entry.value, entry.text)
        if entry.value == "nameplates" then ui.plate = row end
        if entry.value == "gf_raid" and MSUF.Client.SupportsGroupKind("mythicraid") then
            CoreTarget(ui, "gf_mythicraid", "Mythic Raid")
        end
    end
    TimerTexts(ui.items)
    M.EditorSpecs.CollectCastbarFonts(ui.items)
    M.EditorSpecs.CollectClassPowerFonts(ui.items)
    M.EditorSpecs.CollectAuraFonts(ui.items)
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
        item.sortLabel = FoldText(item.label)
        item.words = FoldText(item.group .. " " .. item.label .. " " .. item.id .. " " .. (item.search or ""))
        ui.byId[item.id] = item
    end
    for _, item in ipairs(ui.items) do
        local parent = ui.byId[item.parentId]
        if parent and parent ~= item and parent.group == item.group then item.parent = parent end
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

local nameTerms = FoldText("truncate shorten names short names names too long max characters initials ellipsis "
    .. Tr("Name Shortening") .. " " .. Tr("Max name length") .. " " .. Tr("Max characters"))
local styleTerms = FoldText("style outline shadow rendering text opacity baseline " .. Tr("Text Style") .. " "
    .. Tr("Outline") .. " " .. Tr("Text shadow") .. " " .. Tr("Rendering") .. " " .. Tr("Text opacity") .. " " .. Tr("Baseline"))
local colorTerms = FoldText("color colors colour colours " .. Tr("Text Colors"))
local function Match(ui, item)
    if item.unavailable or ui.group ~= "" and ui.group ~= item.group then return false end
    if ui.query == "" then return true end
    local value = item.linked and item.savedValue and item:savedValue() or item.value
    local saved = ui.media[value]
    if not saved and item.mod and value and value ~= "" and value ~= item.face then
        saved = ui.media[Parts.Core.MSUF_ResolveFontKeyPath(value)]
    end
    local font = FoldText(item.fontText .. " " .. (item.source or "") .. " " .. (value or "")
        .. " " .. (saved and saved.text or "") .. " " .. ((item.names or item.sharedNames) and nameTerms or "")
        .. " " .. (item.scope and styleTerms or "") .. " " .. (item.hasColors and colorTerms or ""))
    for word in ui.query:gmatch("%S+") do
        if not item.words:find(word, 1, true) and not font:find(word, 1, true) then return false end
    end
    return true
end
local function ByName(a, b)
    if a.sortLabel ~= b.sortLabel then return a.sortLabel < b.sortLabel end
    if a.group ~= b.group then return a.group < b.group end
    return a.id < b.id
end
local function CustomFirst(a, b)
    if (a.custom == true) ~= (b.custom == true) then return a.custom == true end
    return ByName(a, b)
end
local function ByModule(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    local x, y = a.parent or a, b.parent or b
    if x ~= y then return x.index < y.index end
    if a == x or b == y then return a ~= b and a == x end
    return a.index < b.index
end
local orders = { menu = ByModule, az = ByName, custom = CustomFirst }
local function NameMatch(ui, row)
    if ui.nameFilter == "supported" then return row.names or row.sharedNames end
    return row.shortened and (ui.nameFilter ~= "custom" or row.ownNames)
end
local function Filtered(ui, row)
    return (ui.only and not row.custom) or (ui.names and not NameMatch(ui, row))
end
local function Group(ui, item)
    if ui.order == "menu" then return item.group end
    if ui.order == "custom" then return item.custom and Tr("Custom") or Tr("Inherited") end
end
local function Browsing(ui)
    return ui.order == "menu" and ui.query == "" and not ui.only and not ui.names
end
local function PreviewHeading(ui)
    local buttons = ui.reset:IsShown() and 182 or ui.expand:IsShown() and 156 or 0
    ui.previewTitle:SetShown(ui.width - ui.col - ui.field - 24 - buttons >= 104)
end
local filterLabels = { active = "Name Shortening", custom = "Custom shortening", supported = "Supports shortening" }
-- Count the result of each quick filter inside the other filter, including search and module.
local function Reindex(ui)
    local visible, count, owned, names = ui.visible, 0, 0, 0
    local anyFrame, first
    for _, item in ipairs(ui.items) do
        item.top, item.heading, item.headTop, item.childCount = nil, nil, nil, 0
        if item.scope and item.custom then anyFrame = true end
        if Match(ui, item) then
            local match = NameMatch(ui, item)
            if item.custom and (not ui.names or match) then owned = owned + 1 end
            if match and (not ui.only or item.custom) then names = names + 1 end
            if not Filtered(ui, item) or ui.retained == item then
                count = count + 1
                visible[count] = item
            end
        end
    end
    for i = #visible, count + 1, -1 do visible[i] = nil end
    table.sort(visible, orders[ui.order])
    ui.browsing = Browsing(ui)
    for _, item in ipairs(visible) do
        if item.parent then item.parent.childCount = item.parent.childCount + 1 end
        local group = Group(ui, item)
        if group then
            if not first or first.heading ~= group then
                first = item
                first.heading, first.n, first.owned = group, 0, 0
            end
            first.n = first.n + 1
            if item.custom then first.owned = first.owned + 1 end
        end
    end
    ui.namesCount, ui.ownedCount = names, owned
    ui.onlyButton:SetText("|cffffb252*|r  " .. Tr("Font overrides") .. "  " .. owned, true)
    ui.namesButton:SetText(Tr(filterLabels[ui.nameFilter]) .. "  " .. names, true)
    ui.onlyButton:SetActive(ui.only)
    ui.namesButton:SetActive(ui.names)
    ui.reset:SetShown(anyFrame and ui.only or false)
    ui.expand:SetShown(ui.browsing and count > 0)
    ui.clear:SetEnabled(ui.only or ui.names or ui.group ~= "" or ui.query ~= "" or ui.order ~= "menu" or ui.nameFilter ~= "active")
    T.SetTranslatedText(ui.total, tostring(count - (ui.retained and 1 or 0)) .. "  " .. Tr("Texts"))
    PreviewHeading(ui)
    if not visible[1] then ui.selected = nil end
end

function UI.EditColors(ui, item, anchor)
    if not item or not item.hasColors or M.BlockCombatAction() then return end
    local targets = item.scope and item.invoke(UI.CoreColors, item) or item:colors()
    if targets and #targets > 0 then
        W.OpenContextColors(anchor, { title = item.label, historySource = "menu:fonts:" .. item.id,
            maxTargets = #targets }, targets, function() M.RequestRefresh(ui.ctx, "font-colors") end)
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
    if row.scope then
        local choices = GP.FontValues(row ~= view.ui.global)
        if row.parent then
            choices[1] = { value = "", text = row.parent.group, fontPath = row.parent.fontPath, translate = false }
        elseif row ~= view.ui.global then
            choices[1] = { value = "", text = Tr("Global Font"), fontPath = view.ui.global.fontPath, translate = false }
        end
        return choices
    end
    return row:values()
end
local function Glyph(parent, texture, size)
    local icon = Pixel(parent:CreateTexture(nil, "OVERLAY"))
    icon:SetSize(size, size)
    icon:SetTexture(texture)
    return icon
end
local function Scissors(parent)
    local icon = Glyph(parent, T.media.nameShortening, 15)
    local c = T.colors.accent
    icon:SetVertexColor(c[1], c[2], c[3], 1)
    return icon
end
local function BuildView(ui, parent)
    local view = { ui = ui }
    local b = UI.Button(parent, "", 200, ROW - 3, function() UI.Select(ui, view.item) end)
    view.frame, b.fontView = b, view
    view.title = UI.Label(b, "", 28, -10, 200)
    view.sub = UI.Label(b, "", 28, -19, 200, T.colors.muted)
    view.arrow = Glyph(b, T.media.collapseArrow, 10)
    view.arrow:SetPoint("LEFT", b, "LEFT", 10, 0)
    local c = T.colors.accent
    view.glow = Pixel(b:CreateTexture(nil, "ARTWORK", nil, -4))
    view.glow:SetAllPoints(b)
    view.glow:SetColorTexture(c[1], c[2], c[3], 0.21)
    view.edge = Pixel(b:CreateTexture(nil, "ARTWORK"))
    view.edge:SetPoint("TOPLEFT")
    view.edge:SetPoint("BOTTOMLEFT")
    view.edge:SetWidth(3)
    view.edge:SetColorTexture(c[1], c[2], c[3], 1)
    view.cut = Scissors(b)
    view.cut:SetPoint("RIGHT", b, "RIGHT", -77, 0)
    view.limit = UI.Label(b, "", 0, 0, 28, c)
    view.limit:ClearAllPoints()
    view.limit:SetPoint("LEFT", view.cut, "RIGHT", 3, 0)
    view.example = UI.Sample(b, 0, -8, 160)
    view.example:SetHeight(22)
    local drop = W.Dropdown(b, "", function() return FieldValues(view) end, 200, { searchable = true, externalFontPreview = true })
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
    local dots = UI.Button(b, "", 34, 22, function()
        local item = view.item
        if not item or not item.hasColors or M.BlockCombatAction() then return end
        if item.scope and not item.category then UI.OpenColors(ui, item)
        else
            ui.colors:Hide()
            UI.EditColors(ui, item, view.dots)
        end
    end)
    dots:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    W.StyleColorActionButton(dots)
    if W.SetControlDisabledReason then
        W.SetControlDisabledReason(dots, function()
            if view.item and not view.item.hasColors then return Tr("No editable colors for the current text style.") end
        end)
    end
    view.dots = dots
    return view
end

local function Subtitle(ui, item)
    if ui.retained == item then return Tr("Uses global settings") end
    local source = not item.shared and item.reason or nil
    if not source and item.custom and (ui.only or ui.order == "custom") then
        if item.scope and not item.sourcesRead then item.invoke(UI.ReadSources, item) end
        local tags = {}
        if item.ownFace then tags[#tags + 1] = Tr("Font") end
        if item.ownStyle then tags[#tags + 1] = Tr("Style") end
        if item.ownColors then tags[#tags + 1] = Tr("Colors") end
        if item.ownNames then tags[#tags + 1] = Tr("Name format") end
        source = #tags > 0 and table.concat(tags, " · ") or item.source
    elseif not source and ui.names and item.shortened then
        source = item.mode == "ABBREV" and Tr("Initials") or item.mode == "ABBREV_CUT" and Tr("Initials + shorten")
            or item.widthLimit and Tr("Limit width") or Tr("Shorten")
    end
    if ui.order ~= "menu" and item ~= ui.global then return item.group .. (source and " · " .. source or "") end
    return source
end
local function PaintSelection(button, amount)
    local view = button.fontView
    view.glow:SetAlpha(amount)
    view.edge:SetAlpha(amount)
end
local function PlaceTitle(ui, v, item, source)
    local show = ui.browsing and (item.childCount or 0) > 0
    local indent = ui.browsing and item.parent and 18 or 0
    local width = ui.col - 34 - indent
    if show then
        if not v.more then
            v.more = UI.Button(v.frame, "", 90, 23, function() UI.ToggleMore(ui, v.item) end)
        end
        local open = ui.more[item.id]
        local size = min(112, floor(ui.col * 0.41))
        width = width - size - 8
        v.more:SetText(M.Format(open and "Less (%d)" or "More (%d)", item.childCount), true)
        v.more:SetActive(open == true)
        Position(v.more, v.frame, ui.col - size - 8, 7, size)
    end
    if v.more then v.more:SetShown(show) end
    if v.indent ~= indent then
        v.arrow:SetPoint("LEFT", v.frame, "LEFT", 10 + indent, 0)
        v.indent = indent
    end
    Position(v.title, v.frame, 28 + indent, source and 3 or 11, width)
    v.sub:SetShown(source ~= nil)
    if source then
        Position(v.sub, v.frame, 28 + indent, 19, width)
        T.SetTranslatedText(v.sub, source)
    end
end
local function PaintView(ui, v, item, top)
    local w, col, field = ui.width, ui.col, ui.field
    local selected, changed = ui.selected == item, v.item ~= item
    if changed then
        v.drop:Hide()
        v.drop._msuf2FieldItem, v.drop._msuf2EmptyChoice = nil, nil
    end
    v.item = item
    Position(v.frame, v.frame:GetParent(), 0, top, w)
    W.AnimateDisclosure(v.arrow, selected, changed)
    W.HighlightMotion(v.frame, v.selected, selected, PaintSelection, changed)
    v.selected = selected
    local source = Subtitle(ui, item)
    PlaceTitle(ui, v, item, source)
    T.SetTranslatedText(v.title, item.label .. (item.custom and "  |cffffb252*|r" or ""))
    local retained = ui.retained == item
    local btn = v.drop
    btn:Show()
    Position(btn, v.frame, col, 6, field)
    local inherited = item.linked or item.scope and GP.IsFrameScope(item.scope) and item.value == ""
    btn:SetText(inherited and UI.LinkIcon .. item.fontText or item.fontText, true)
    btn.value = item.value
    W.SetControlEnabled(btn, item.enabled)
    local cut = item.shortened and not retained
    v.cut:SetShown(cut == true)
    v.limit:SetShown(cut == true)
    if cut then T.SetTranslatedText(v.limit, item.mode == "ABBREV" and "ABC" or tostring(item.limit or "")) end
    v.example:SetShown(not retained)
    if retained then
        if not v.undo then
            v.undo = UI.Button(v.frame, "Undo", 72, 23, function()
                if M.BlockCombatAction() or not ui.undoStep or ui.retained ~= v.item
                    or ui.undoStep ~= M.historyUndo[#M.historyUndo] then return end
                M.Undo()
                UI.Refresh(ui)
            end)
        end
        Position(v.undo, v.frame, col + field + 16, 7)
        v.undo:Show()
    else
        if v.undo then v.undo:Hide() end
        Position(v.example, v.frame, col + field + 16, 8, max(32, w - col - field - (cut and 116 or 70)))
        UI.PaintExample(v.example, item)
    end
    W.SetControlEnabled(v.dots, item.hasColors == true)
    v.frame:Show()
end

-- Same accent and horizontal rule as the Nameplates inspector. Reuse section frames while scrolling.
function UI.Heading(parent, text, scissors)
    local h = Pixel(CreateFrame("Frame", nil, parent))
    h:SetHeight(26)
    local c = T.colors.accent
    if scissors then
        h.icon = Scissors(h)
        h.icon:SetPoint("LEFT", h, "LEFT", 0, 0)
    end
    h.name = T.Font(h, "GameFontNormal", text, c, "accordion")
    h.name:SetPoint("LEFT", h, "LEFT", scissors and 21 or 0, 0)
    h.name:SetWordWrap(false)
    h.rule = Pixel(h:CreateTexture(nil, "BORDER"))
    h.rule:SetColorTexture(c[1], c[2], c[3], 0.46)
    h.rule:SetHeight(1)
    h.rule:SetPoint("LEFT", h.name, "RIGHT", 10, 0)
    h.rule:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    return h
end
local function Header(ui, idx, item, y)
    local h = ui.headers[idx]
    if not h then
        h = UI.Heading(ui.child, "")
        h.toggle = CreateFrame("Button", nil, h)
        h.toggle:SetAllPoints(h)
        h.toggle:SetScript("OnClick", function() UI.ToggleGroup(ui, h.item.heading) end)
        local hover = h.toggle:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(0.15, 0.55, 0.9, 0.12)
        h.arrow = Glyph(h, T.media.collapseArrow, 11)
        h.arrow:SetPoint("LEFT", h, "LEFT", 4, 0)
        h.count = UI.Label(h, "", 0, 0, 158, T.colors.muted)
        h.count:ClearAllPoints()
        h.count:SetPoint("RIGHT", h, "RIGHT", -4, 0)
        h.count:SetJustifyH("RIGHT")
        h.rule:SetPoint("RIGHT", h.count, "LEFT", -8, 0)
        ui.headers[idx] = h
    end
    if h.top ~= y then
        Position(h, ui.child, 6, y + 3)
        h.top = y
    end
    if h.listWidth ~= ui.width then
        h:SetWidth(ui.width - 10)
        h.listWidth = ui.width
    end
    if h.item ~= item or h.serial ~= ui.serial then
        h.toggle:SetShown(ui.browsing)
        h.arrow:SetShown(ui.browsing)
        h.name:SetPoint("LEFT", h, "LEFT", ui.browsing and 23 or 0, 0)
        if ui.browsing then W.AnimateDisclosure(h.arrow, ui.expanded[item.heading] == true, h.item ~= item) end
        h.item, h.serial = item, ui.serial
        T.SetTranslatedText(h.name, item.heading)
        local suffix = item.owned > 0 and not ui.only and ui.order == "menu"
            and ("   ·   " .. item.owned .. " " .. Tr("Custom")) or ""
        T.SetTranslatedText(h.count, tostring(item.n) .. suffix)
        h.count:SetWidth(min(ui.width * 0.4, h.count:GetStringWidth() + 8))
    end
    if idx > (ui.shownHeaders or 0) then h:Show() end
end
local function Paint(ui)
    if ui.layout then return end
    local top = ui.scroll:GetVerticalScroll() or 0
    local bottom = top + ui.height
    local n, headers = 0, 0
    local first, last = 1, #ui.lines
    -- A collapsed list is a continuous strip of equal-height headings.
    -- Between row boundaries the scroll frame alone moves the content.
    if ui.headersOnly and not ui.shift then
        first = max(1, floor(top / HEADER) + 1)
        last = min(last, floor(bottom / HEADER) + 1)
        if ui.firstHeader == first and ui.lastHeader == last and ui.headerSerial == ui.serial
            and ui.headerWidth == ui.width then return end
        ui.firstHeader, ui.lastHeader = first, last
        ui.headerSerial, ui.headerWidth = ui.serial, ui.width
    else
        ui.firstHeader = nil
    end
    for i = first, last do
        local item = ui.lines[i]
        local y = item.top
        local shift = ui.shift and i > ui.split and ui.shift or 0
        local start = (item.headTop or y) + shift
        if start > bottom then break end
        if item.headTop and start + HEADER > top then
            headers = headers + 1
            Header(ui, headers, item, start)
        end
        if y then y = y + shift end
        if y and y + ROW > top and y < bottom then
            n = n + 1
            local view = ui.pool[n]
            if not view then view = BuildView(ui, ui.child) ui.pool[n] = view end
            if view.item ~= item or view.dirty then
                PaintView(ui, view, item, y)
                view.dirty = nil
            elseif view.top ~= y then
                Position(view.frame, ui.child, 0, y)
            end
            view.top = y
        end
    end
    for i = n + 1, ui.shownRows or 0 do ui.pool[i].frame:Hide() ui.pool[i].item = nil end
    for i = headers + 1, ui.shownHeaders or 0 do ui.headers[i]:Hide() end
    ui.shownRows, ui.shownHeaders = n, headers
end

-- Measure the one shared editor once. During the fold only its clip, scroll range and visible row positions move.
local function FrameLayout(ui, gap, offset)
    ui.layout = true
    local shift = gap - ui.finalGap
    ui.shift = shift ~= 0 and shift or nil
    ui.clip:SetHeight(max(1, gap - 4))
    ui.clip:SetShown(gap > 0)
    local height = max(1, ui.contentHeight + shift)
    ui.child:SetHeight(height)
    ui.scroll:SetVerticalScroll(max(0, min(offset, height - ui.height)))
    ui.layout = nil
    Paint(ui)
end
local function PaintFold(driver)
    driver.idle = not driver:GetScript("OnUpdate")
    if driver.cancel then return end
    local ui = driver.ui
    local gap = floor(driver.channels[1].value + 0.5)
    FrameLayout(ui, gap, driver.channels[2].value)
    if not ui.selected and gap == 0 then ui.details:Hide() end
end
local function Fold(ui, gap, offset, target)
    local driver = ui.motion
    if not driver then
        driver = W.CreateLayoutMotion(ui.panel, PaintFold)
        driver.ui, ui.motion = ui, driver
        driver.channels[1], driver.channels[2] = { velocity = 0 }, { velocity = 0 }
    end
    driver.channels[1].value, driver.channels[1].target = gap, ui.finalGap
    driver.channels[2].value, driver.channels[2].target = offset, target
    FrameLayout(ui, gap, offset)
    driver.idle = false
    W.PlayLayoutMotion(driver)
end
-- Keep the filtered catalog intact for counts and navigation. Only build
-- lines for rows or group headings that have a place in this layout.
local function Project(ui)
    local lines, n, open, any = ui.lines, 0, true, false
    for _, row in ipairs(ui.visible) do
        if row.heading and ui.browsing then
            open = ui.expanded[row.heading] == true
            if open then any = true end
        end
        local child = ui.browsing and row.parent and not row.parent.unavailable
        row.display = open and (not child or ui.more[row.parentId] == true)
        if not row.display then row.top = nil end
        if row.display or row.heading then
            n = n + 1
            lines[n] = row
        end
    end
    for i = n + 1, #lines do lines[i] = nil end
    ui.anyExpanded = any
    if ui.browsing then ui.expand:SetText(Tr(any and "Collapse all" or "Expand all"), true) end
end
local function RevealRow(ui, row)
    if not row or row == ui.global or not ui.browsing then return end
    ui.expanded[row.group] = true
    if row.parent then ui.more[row.parentId] = true end
end
local function PlaceList(ui, focus, previous, animate)
    local current = ui.motion and ui.motion:GetScript("OnUpdate")
    local initial = current and ui.motion.channels[1].value or ui.finalGap or 0
    local offset = ui.scroll:GetVerticalScroll() or 0
    if current then
        ui.motion.cancel = true
        ui.motion:Stop()
        ui.motion.cancel = nil
    end
    ui.layout = true
    Project(ui)
    local selected, pos = ui.selected, 0
    if selected and selected ~= ui.global then
        local found
        for _, row in ipairs(ui.lines) do if row == selected and row.display then found = true break end end
        if not found then ui.selected, selected = nil, nil end
    end
    ui.empty:SetShown(not selected and not ui.visible[1])
    local gap = selected and UI.LayoutDetails(ui, selected) or 0
    if not selected and not animate then ui.details:Hide() end
    local anchor = selected or previous
    local oldTop = anchor and anchor.top or 0
    ui.finalGap, ui.split = gap, 0
    if anchor == ui.global then
        Position(ui.clip, ui.child, 0, 0, ui.width)
        pos = gap
    end
    ui.headersOnly = gap == 0
    for i, item in ipairs(ui.lines) do
        item.headTop = item.heading and pos or nil
        if item.heading then pos = pos + HEADER end
        if item.display then
            ui.headersOnly = false
            item.top = pos
            pos = pos + ROW
        end
        if anchor == item and item.display then
            ui.split = i
            Position(ui.clip, ui.child, 0, pos, ui.width)
            pos = pos + gap
        end
    end
    ui.contentHeight, ui.serial = pos, (ui.serial or 0) + 1
    ui.child:SetWidth(ui.width)
    for _, view in ipairs(ui.pool) do view.dirty = true end
    PaintView(ui, ui.pin, ui.global, ui.pinTop)
    local target = focus and (selected and selected.top or 0) or offset
    if animate then
        if selected then
            offset = max(0, offset + (selected.top or 0) - oldTop)
            local top = selected.top or 0
            target = min(top, max(offset, top + ROW + gap - ui.height + 6))
            if selected ~= previous then initial = 0 end
        end
        Fold(ui, initial, offset, max(0, min(target, pos - ui.height)))
    else
        FrameLayout(ui, gap, target)
    end
end
local function FinishEdit(ui)
    ui.colors:Hide()
    W.CloseDropdown()
    ui.pendingLength = nil
    if ui.flush then ui.flush() end
end
function UI.ToggleMore(ui, row)
    if not ui.browsing or not row or M.BlockCombatAction() then return end
    FinishEdit(ui)
    ui.more[row.id] = not ui.more[row.id]
    PlaceList(ui)
end
function UI.ToggleGroup(ui, group)
    if not ui.browsing or M.BlockCombatAction() then return end
    FinishEdit(ui)
    local open = not (group and ui.expanded[group] or group == nil and ui.anyExpanded)
    for _, row in ipairs(ui.visible) do
        if not group or row.group == group then
            ui.expanded[row.group] = open
            if row.childCount > 0 then ui.more[row.id] = not group and open or false end
        end
    end
    PlaceList(ui)
end
local function CatalogChanged(ui)
    if ui.revision ~= providerRevision then return true end
    for _, changed in pairs(ui.catalogChecks) do if changed() then return true end end
end
function UI.Refresh(ui, focus)
    if ui.layout or ui.refreshing then return end
    ui.refreshing = true
    local previous = (ui.only or ui.names) and ui.selected and not Filtered(ui, ui.selected) and ui.selected
    if CatalogChanged(ui) then
        local selected, scope = ui.selected, ui.scope.scope
        ui.items, ui.plate, ui.retained = {}, nil, nil
        Collect(ui)
        ui.module:SetValues(ui.groups)
        ui.scope = ui.byId[scope] or ui.global
        ui.selected = selected and ui.byId[selected.id]
    end
    RefreshMedia(ui)
    UpdateRow(ui, ui.global)
    for _, row in ipairs(ui.items) do UpdateRow(ui, row) end
    local undo = M.historyUndo
    local last = undo and undo[#undo]
    -- Only a new edit can offer inline Undo. Toolbar Undo exposes an older entry.
    if previous and previous ~= ui.global and Filtered(ui, previous) and last and last ~= ui.historyStep
        and (not ui.historyStep or undo[#undo - 1] == ui.historyStep) then
        ui.retained, ui.undoStep = previous, last
    end
    if ui.retained and (ui.selected ~= ui.retained or not Filtered(ui, ui.retained) or last ~= ui.undoStep) then
        ui.retained, ui.undoStep = nil, nil
    end
    ui.historyStep = last
    Reindex(ui)
    PlaceList(ui, focus)
    if ui.colorRow then UI.RefreshColors(ui) end
    ui.refreshing = nil
end
function UI.Select(ui, item, force)
    if not item or M.BlockCombatAction() then return end
    RevealRow(ui, item)
    ui.colors:Hide()
    local previous = ui.selected
    local nextItem = (previous ~= item or force) and item or nil
    if previous ~= nextItem then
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
        GP.G()._fontScopeKey = nextItem.category and "shared" or nextItem.scope == "gf_mythicraid" and "gf_raid" or nextItem.scope
    end
    PlaceList(ui, nextItem ~= nil, previous, not force and (previous ~= nextItem))
end

local function Filter(ui)
    ui.colors:Hide()
    ui.retained = nil
    Reindex(ui)
    PlaceList(ui, true)
end
function UI.Clear(ui)
    ui.group, ui.query, ui.only, ui.names = "", "", false, false
    ui.order, ui.nameFilter = "menu", "active"
    ui.sort:SetValue(ui.order)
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
    local p = ui.toolbar
    local search = W.TextInput(p, "", 230)
    search._msuf2Title:Hide()
    search:SetMaxLetters(80)
    ui.search = search
    local lens = Glyph(search, "Interface\\Common\\UI-Searchbox-Icon", 14)
    lens:SetPoint("LEFT", search, "LEFT", 7, 0)
    search:SetTextInsets(26, 6, 0, 0)
    local hint = UI.Label(search, "", 26, -6, 190, T.colors.muted)
    T.SetTranslatedText(hint, M.Format("Find in %s", Tr("Global Font")))
    ui.hint = hint
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    search:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        text = FoldText(text):match("^%s*(.-)%s*$")
        if ui.query == text then return end
        ui.query = text
        Filter(ui)
    end)
    local group = W.Dropdown(p, "All modules", ui.groups, 148, { searchable = true })
    group._msuf2Title:Hide()
    group:SetValue("")
    group:SetOnValueChanged(function(v)
        ui.group = v
        if v ~= "" then ui.expanded[v] = true end
        group:SetValue(v)
        Filter(ui)
    end)
    ui.module = group
    ui.onlyButton = UI.Button(p, "Font overrides", 136, 26, function()
        ui.only = not ui.only
        Filter(ui)
    end)
    ui.namesButton = UI.Button(p, "Name Shortening", 186, 26, function()
        ui.names = not ui.names
        Filter(ui)
    end)
    ui.namesIcon = Scissors(ui.namesButton)
    ui.namesIcon:SetPoint("LEFT", ui.namesButton, "LEFT", 7, 0)
    local label = ui.namesButton._msuf2Label
    label:ClearAllPoints()
    label:SetPoint("LEFT", ui.namesButton, "LEFT", 24, 0)
    label:SetPoint("RIGHT", ui.namesButton, "RIGHT", -4, 0)
    local filters = M.ValueTextList("active", "Currently shortened", "custom", filterLabels.custom, "supported", filterLabels.supported)
    local function SetFilter(value)
        ui.nameFilter, ui.names = value, true
        Filter(ui)
    end
    ui.namesMode = UI.Button(p, "", 26, 26, function(self) W.OpenDropdown(self, filters, ui.nameFilter, SetFilter) end)
    ui.namesMode._msuf2DropdownPreferredWidth = 250
    Glyph(ui.namesMode, T.media.dropdownChevron, 12):SetPoint("CENTER")
    local order = M.ValueTextList("menu", "Menu order", "az", "A–Z", "custom", "Custom first")
    ui.sort = W.Dropdown(p, "", order, 152)
    ui.sort._msuf2Title:Hide()
    ui.sort:SetValue(ui.order)
    ui.sort:SetOnValueChanged(function(value)
        ui.order = value
        ui.sort:SetValue(value)
        Filter(ui)
    end)
    ui.total = UI.Label(p, "", 0, 0, 90, T.colors.muted)
    ui.total:SetJustifyH("RIGHT")
    ui.clear = UI.Button(p, "Clear", 78, 26, function() UI.Clear(ui) end)
    ui.reset = UI.Button(p, "Reset font styles", 148, 20, function() ResetStyles(ui) end)
    GP.RegisterControl(ui.reset, Parts.Meta("scope.overrides.reset", "action"), "Reset font styles", "button")
    GP.RegisterControl(group, Parts.Meta("scope.selector", "ephemeral"), "Editing:", "dropdown", ui.groups)
    ui.expand = UI.Button(p, "Expand all", 150, 21, function() UI.ToggleGroup(ui) end)
    ui.caption = UI.Label(p, "Text", 26, -48, 120, T.colors.muted)
    ui.faceTitle = UI.Label(p, "Font", 160, -48, 120, T.colors.muted)
    ui.previewTitle = UI.Label(p, "Preview", 350, -48, 104, T.colors.muted)
    ui.empty = UI.Label(ui.panel, "No results", PAD, -16, 280, T.colors.muted)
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
local function SizeBar(ui, w)
    local p, stacked = ui.toolbar, w < 1090
    local h = stacked and 80 or 46
    local groupWidth = min(224, floor(w * (stacked and 0.32 or 0.19)))
    local sortWidth = min(172, floor(w * (stacked and 0.27 or 0.145)))
    local ownWidth = stacked and min(160, floor(w * 0.25)) or 150
    local nameWidth = stacked and min(219, floor(w * 0.36)) or 202
    local left = stacked and PAD or w - ownWidth - nameWidth - 214
    local right = stacked and w or left - 8
    local x = right - sortWidth - groupWidth - 8
    local y = stacked and 43 or 9
    ui.search:SetSize(x - PAD - 8, 26)
    ui.hint:SetWidth(x - PAD - 42)
    Position(ui.search, p, PAD, 9)
    Position(ui.module, p, x, 9, groupWidth)
    Position(ui.sort, p, right - sortWidth, 9, sortWidth)
    Position(ui.onlyButton, p, left, y, ownWidth)
    left = left + ownWidth + 6
    Position(ui.namesButton, p, left, y, nameWidth)
    Position(ui.namesMode, p, left + nameWidth + 1, y)
    left = left + nameWidth + 32
    Position(ui.total, p, left, y + 6, w - left - 90)
    Position(ui.clear, p, w - 80, y, 80)
    Position(ui.caption, p, 28, h)
    Position(ui.faceTitle, p, ui.col, h)
    Position(ui.previewTitle, p, ui.col + ui.field + 16, h)
    Position(ui.reset, p, w - 182, h - 4, 182)
    Position(ui.expand, p, w - 156, h - 4, 156)
    PreviewHeading(ui)
    ui.pinTop = h + 22
    p:SetSize(w + 22, ui.pinTop + ROW + 4)
end
local function Fit(ui)
    local w = max(540, ui.ctx.width - 22)
    if ui.width ~= w then
        ui.col, ui.field = floor(w * 0.31), floor(w * 0.275)
        ui.width = w
        ui.header.originalWidth = w + 22
        SizeBar(ui, w)
        ui.header.originalHeight = ui.toolbar:GetHeight()
    end
    local view = M.scrollFrame and M.scrollFrame:GetHeight() or 0
    local h = max(120, (view > 0 and view or 600) - 12)
    if ui.bodyWidth == w and ui.height == h - 12 then return end
    ui.bodyWidth, ui.height = w, h - 12
    ui.panel:SetSize(w + 22, h)
    ui.ctx:SetContentHeight(h + 8)
    if ui.ready then PlaceList(ui) end
end

local function CopyExpansion(values)
    local result = {}
    for key, open in pairs(values or {}) do if open then result[key] = true end end
    return result
end
function UI.Build(ctx)
    local builder = W.PageBuilder(ctx)
    local toolbar = builder:Section("", 112)
    toolbar.title:Hide()
    local panel = T.Panel(ctx.wrapper, nil, T.colors.panel, T.colors.border, "card")
    panel:SetPoint("TOPLEFT", ctx.wrapper, "TOPLEFT", 12, 0)
    local ui = { panel = panel, toolbar = toolbar, ctx = ctx, pool = {}, headers = {}, items = {}, visible = {},
        lines = {}, expanded = {}, more = {},
        query = "", group = "", names = false, only = false, order = "menu", nameFilter = "active" }
    function ui.fit() Fit(ui) end
    ui.header = W.AttachStickyPageHeader(toolbar, { ctx = ctx, builder = builder, gap = 4,
        dynamicHeight = true, onActivate = ui.fit })
    if ctx.entry then
        ctx.entry.fontList = ui
        local nav = M.PageNavigation(ctx.entry)
        function nav:Capture()
            return { selected = ui.selected and ui.selected.id, scope = ui.scope.id,
                query = ui.search:GetText(), group = ui.group, names = ui.names, only = ui.only,
                order = ui.order, nameFilter = ui.nameFilter, expanded = CopyExpansion(ui.expanded), more = CopyExpansion(ui.more) },
                ui.scroll:GetVerticalScroll()
        end
        function nav:Restore(state, offset)
            ui.group, ui.names, ui.only = state.group, state.names, state.only
            ui.order, ui.nameFilter = state.order or "menu", state.nameFilter or "active"
            ui.expanded, ui.more = CopyExpansion(state.expanded), CopyExpansion(state.more)
            ui.scope = ui.byId[state.scope] or ui.global
            GP.G()._fontScopeKey = ui.scope.category and "shared" or ui.scope.id == "gf_mythicraid" and "gf_raid" or ui.scope.id
            ui.query = FoldText(state.query):match("^%s*(.-)%s*$")
            ui.search:SetText(state.query)
            ui.module:SetValue(state.group)
            ui.sort:SetValue(ui.order)
            ui.selected, ui.retained = ui.byId[state.selected], nil
            UI.Refresh(ui)
            ui.scroll:SetVerticalScroll(min(offset or 0, max(0, ui.child:GetHeight() - ui.height)))
            Paint(ui)
        end
    end
    Collect(ui)
    local requested = GP.CurrentFontScope()
    ui.scope = ui.byId[requested] or ui.global
    if ui.scope ~= ui.global then
        ui.selected = ui.scope
        ui.expanded[ui.scope.group] = true
        if ui.scope.parent then ui.more[ui.scope.parentId] = true end
    end
    ui.scroll, ui.child = M.EditorShellPanels.ScrollPanel(panel, 6)
    ui.clip = Pixel(CreateFrame("Frame", nil, ui.child))
    ui.clip:SetClipsChildren(true)
    ui.details = T.Panel(ui.clip, nil, T.colors.panel, T.colors.border, "card")
    ui.details:SetPoint("TOPLEFT", ui.clip, "TOPLEFT")
    ui.details:Hide()
    Toolbar(ui)
    Fit(ui)
    UI.BuildDetails(ui)
    ui.ready = true
    ui.scroll:HookScript("OnVerticalScroll", function() Paint(ui) end)
    local function Refresh()
        local key = GP.CurrentFontScope()
        if key ~= ui.scope.scope and not (key == "gf_raid" and ui.scope.scope == "gf_mythicraid")
            and not (key == "shared" and ui.scope.category) then
            ui.scope = ui.byId[key] or ui.global
            ui.selected = ui.scope
            ui.expanded[ui.scope.group] = true
            if ui.scope.parent then ui.more[ui.scope.parentId] = true end
            UI.Clear(ui)
        end
        UI.Refresh(ui)
    end
    M.TrackRefresh(ctx, Refresh)
    if ctx.AddResizeCallback then ctx:AddResizeCallback(ui.fit) end
    panel:HookScript("OnShow", ui.fit)
    panel:HookScript("OnHide", function()
        if ui.motion then ui.motion:Stop() end
        ui.colors:Hide()
        ui.search:ClearFocus()
        ui.input:ClearFocus()
        ui.pendingLength = nil
        ui.flush()
    end)
    UI.Refresh(ui, true)
end
