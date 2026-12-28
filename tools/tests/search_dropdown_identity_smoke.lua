-- A dropdown value refresh must preserve its authored search identity while
-- function-valued choice providers follow the current editor state.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- The editor's rows answer search from its own registry; a page that stays (Colors) still registers its dropdowns live.
local mw = MenuWorld.Open(root, flavor, { page = "opt_colors", locale = locale })
local M, api = mw.M, mw.M.Search._CoreAPI
local function Ready()
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not settle")
end
-- A closed color section builds its controls on first open.
M.Widgets.EnsureSectionContent(M.cache.opt_colors.sections.colors_status_text)
Ready()
local id = "menu2.opt.colors.advanced.status.text.color.indicator"
local catalog = assert(M.RuntimeControlCatalog.Get(id), "the Colors page did not register its indicator dropdown")
local widget, label = catalog.widget, "Indicator"
assert(catalog.label == label, "selected value replaced the control catalog label")
local meta = assert(widget._msuf2SearchMeta)
local controlId, identityKey, help, keywords = meta.controlId, meta.identityKey, meta.help, meta.keywords
assert(controlId == id and identityKey, "the dropdown carries no authored identity to preserve")
local choice = "SearchFirstChoice"
local function Values()
    return { { value = "TEST", text = "Stable selected label" }, { value = "OTHER", text = choice } }
end
widget:SetValues(Values)
local function Row()
    Ready()
    for _, row in ipairs(api.GetSearchRecords()) do
        if M.Search.StaticIndex.TargetField(row, "controlId") == id then return row end
    end
    error("dropdown lost its exact record")
end
widget:SetValue("TEST")
assert(Row().haystack:find("searchfirstchoice", 1, true), "initial choices were not indexed")
choice = "SearchSecondChoice"
widget:SetValue("TEST")
local row = Row()
assert(row.label == M.Tr(label), "selected choice renamed the live search result")
meta = assert(widget._msuf2SearchMeta)
assert(row.haystack:find("searchsecondchoice", 1, true), "dynamic choices stayed stale when the value was unchanged")
assert(not row.haystack:find("searchfirstchoice", 1, true), "obsolete choice survived re-registration")
assert(M.RuntimeControlCatalog.Get(id).label == label, "visible choice renamed the authored search label")
assert(meta.controlId == controlId and meta.identityKey == identityKey and meta.help == help and meta.keywords == keywords,
    "SetValues discarded authored navigation/help metadata")
-- Hover may repaint the field, but never reresolve a dynamic list, replace
-- search metadata or call the value setter. Several crosses in one tick
-- should also produce only one (the last) scene sample.
local W, env = M.Widgets, mw.env
local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(400, 400)
local reads, writes, paints = 0, 0, {}
local function Items()
    reads = reads + 1
    return { { value = "saved", text = "Saved" }, { value = 0, text = "First" },
        { value = false, text = "Second", icon = 134400 }, { value = 3, text = "Disabled", disabled = true } }
end
local field = W.Dropdown(parent, "Indicator", Items, 220)
field:SetValue("saved")
field:SetOnValueChanged(function() writes = writes + 1 end)
local function Find(owner, value)
    for _, entry in ipairs(mw.world.widgets.frames) do
        if entry._msuf2Owner == owner and entry._msuf2Value == value and entry:IsVisible() then return entry end
    end
    error("missing choice " .. tostring(value))
end
local function Hover(owner, value, event)
    MenuWorld.FireScript(Find(owner, value), event or "OnEnter")
end
local caption = field._msuf2Label
local saved = caption:GetText()
field:Click("LeftButton")
local initialReads = reads
Hover(field, false)
mw:RunTimers()
assert(caption:GetText() == M.Tr("Second") and field._msuf2Icon:IsShown(), "plain field missed its hover sample")
assert(field:GetValue() == "saved" and writes == 0 and field._msuf2RawText == saved, "hover committed a choice")
Hover(field, false, "OnLeave")
mw:RunTimers()
assert(caption:GetText() == saved and not field._msuf2Icon:IsShown(), "leave retained field art")
assert(reads == initialReads, "hover reran a dynamic choice provider")
W.CloseDropdown()
local function Sample(value) paints[#paints + 1] = { value } end
W.BindDropdownPreview(field, Sample)
field:Click("LeftButton")
Hover(field, 0)
Hover(field, 0, "OnLeave")
Hover(field, false)
mw:RunTimers()
assert(#paints == 1 and paints[1][1] == false, "hover failed to coalesce")
Hover(field, false)
mw:RunTimers()
assert(#paints == 1, "same choice repainted")
field:RefreshPreview()
assert(caption:GetText() == M.Tr("Second"), "refresh hid an active sample")
for _ = 1, 50 do
    Hover(field, "saved")
    Hover(field, 3)
    Hover(field, 0)
    Hover(field, false)
end
mw:RunTimers()
assert(#paints == 1, "intermediate rows repainted within one frame")
Hover(field, 3)
mw:RunTimers()
assert(#paints == 2 and paints[2][1] == nil and caption:GetText() == saved, "disabled choice retained a draft")
Hover(field, 0)
W.CloseDropdown()
mw:RunTimers()
assert(#paints == 2 and writes == 0, "a queued hover survived close")
field:Click("LeftButton")
Hover(field, 0)
field:SetValue(0)
mw:RunTimers()
assert(#paints == 2 and writes == 0, "queued hover ignored a new selection")
W.CloseDropdown()
field:SetValue("saved")
field:Click("LeftButton")
Hover(field, 0)
mw:RunTimers()
Hover(field, 0, "OnClick")
mw:RunTimers()
assert(field:GetValue() == 0 and writes == 1 and caption:GetText() == M.Tr("First"), "click restored an old value")
local button = env.CreateFrame("Button", nil, parent)
button:SetSize(140, 24)
W.BindDropdownPreview(button, Sample)
W.OpenDropdown(button, Items(), 0, function() error("hover ran a command") end)
Hover(button, false)
mw:RunTimers()
assert(paints[#paints][1] == false, "raw menu button missed preview")
W.CloseDropdown()
assert(paints[#paints][1] == nil, "raw menu kept its draft")
local picker = M.Theme.Button(parent, "Saved", 150, 24)
picker._msuf2DropdownSearchable = true
local entries, search = Items()
W.OpenDropdown(picker, entries, "saved", function() error("filter ran a command") end)
for _, frame in ipairs(mw.world.widgets.frames) do
    local box = frame._msuf2SearchBox
    if box and box._msuf2Values == entries then search = box end
end
Hover(picker, 0)
mw:RunTimers()
assert(search):SetText("Sec")
MenuWorld.FireScript(search, "OnTextChanged")
assert(picker._msuf2Label:GetText() == M.Tr("Saved"), "filter retained an old sample")
Hover(picker, false)
mw:RunTimers()
assert(picker._msuf2Label:GetText() == M.Tr("Second"), "filter hid the saved row and disabled sampling")
W.CloseDropdown()
assert(picker._msuf2Label:GetText() == M.Tr("Saved"), "filtered menu retained its draft")
W.OpenDropdown(picker, Items(), "saved", function() picker:SetText("Committed") end)
Hover(picker, 0)
mw:RunTimers()
assert(picker._msuf2Label:GetText() == M.Tr("First"), "button picker did not sample")
Hover(picker, 0, "OnClick")
assert(picker._msuf2Label:GetText() == M.Tr("Committed"), "button restored over a click")
W.OpenDropdown(picker, Items(), nil, function() error("command menu executed") end)
Hover(picker, false)
mw:RunTimers()
assert(picker._msuf2Label:GetText() == M.Tr("Committed"), "command menu lost its caption")
W.CloseDropdown()
-- A numbered swatch serves many resources. Open the same record as the palette and the full results page.
if flavor == "Mists" or flavor == "Mainline" then
    local colors = M.ColorsPage
    local function OpenSlot(query, slot, direct, token, visible)
        local record
        for _, entry in ipairs(api.SearchPages(query)) do
            local target = entry.exactTarget
            if target and colors.NATIVE_CLASS_POWER_COLOR_STATES[target.controlId] == slot then
                record = entry
                break
            end
        end
        assert(record, "missing resource swatch for " .. query)
        local target, label = record.exactTarget, record.anchorFallback or record.label
        local opened, focused, exact
        if direct then
            local called
            called, opened, focused, exact = M.SearchBridge.OpenSearchTarget(record.key, query, label, record.anchor, record.route, target)
            assert(called, query)
        else
            opened, focused, exact = M.Search.OpenTarget(record.key, query, label, record.anchor, record.route, target)
        end
        Ready()
        local selector = assert(M.RuntimeControlCatalog.Get(colors.NATIVE_CLASS_POWER_SELECTOR)).widget
        local swatch = assert(M.RuntimeControlCatalog.Get(target.controlId)).widget
        assert(selector:IsShown() and selector:GetValue() == token and M.colorsCPToken == token, query)
        assert(opened and focused == visible and exact == visible and swatch:IsShown() == visible, query)
        assert((M.pageHistoryAnchor == target.controlId) == visible, query)
    end
    Ready()
    OpenSlot("runes 5", 5, true, "RUNES", true)
    OpenSlot("runes 5", 5, false, "RUNES", true)
    OpenSlot("chi runes 5", 5, true, "RUNES", true)
    OpenSlot("combo points 4", 4, false, "COMBO_POINTS", true)
    if flavor == "Mists" then
        OpenSlot("resources 6", 6, true, "COMBO_POINTS", false)
        OpenSlot(M.Tr("Runes") .. " 6", 6, false, "RUNES", true)
        OpenSlot("resources 6", 6, false, "RUNES", true)
        local prior = M.GetPageHistoryState()
        OpenSlot("soul shards 6", 6, true, "SOUL_SHARDS", false)
        assert(not M.pageHistoryAnchor and M.GetPageHistoryState().backCount == prior.backCount, "route recorded an unavailable slot")
    end
    local slot = flavor == "Mists" and 6 or 8
    local token = flavor == "Mists" and "RUNES" or "MAELSTROM"
    local query = flavor == "Mists" and "runes 6" or "maelstrom weapon 8"
    assert(mw:Select("home"))
    Ready()
    local function Tab(key, canBack, canForward)
        local tabs = assert(M.RuntimeControlCatalog.Get("menu2.opt.colors.advanced.preview.scope.selector")).widget
        for i, item in ipairs(tabs.values) do
            if item.value == key then
                tabs.buttons[i]:Click("LeftButton")
                Ready()
                local state = M.GetPageHistoryState()
                assert(M.colorsPainterCategory == key and state.canBack == canBack and state.canForward == canForward)
                assert(M.pageHistoryBackButton:IsEnabled() == canBack and M.pageHistoryForwardButton:IsEnabled() == canForward, key)
                return
            end
        end
        error("missing color tab " .. key)
    end
    local function OpenHiddenResult(forward)
        api.OpenSearchResults("resources " .. slot)
        Ready()
        assert(M.activeKey == "search" and M.pageForwardStack[1] == forward)
        for _, row in ipairs(M.cache.search._msuf2SearchView.rows) do
            local exact = row.rec and row.rec.exactTarget
            if row.button:IsShown() and row.button:IsEnabled() and not row.noOpen and exact
                and colors.NATIVE_CLASS_POWER_COLOR_STATES[exact.controlId] == slot then
                row.button:Click("LeftButton")
                Ready()
                return
            end
        end
        error("missing numbered swatch in all results")
    end
    -- A numbered swatch carried into Unit Frames is not a second destination on that tab.
    OpenSlot("combo points 4", 4, true, "COMBO_POINTS", true)
    Tab("unit", true, false)
    OpenHiddenResult(nil)
    assert(M.activeKey == "opt_colors" and M.colorsPainterCategory == "resources" and not M.pageHistoryAnchor)
    assert(M.GetPageHistoryState().previousPage == "opt_colors", "missing category change")
    Tab("unit", true, false)
    assert(M.GetPageHistoryState().previousPage == "home", "stale resource ID added a second Unit Frames stop")
    assert(M.GoBackPage() and M.activeKey == "home")
    Ready()
    OpenSlot(query, slot, true, token, true)
    assert(mw:Select("profiles") and M.GoBackPage())
    Ready()
    local selector = M.RuntimeControlCatalog.Get(colors.NATIVE_CLASS_POWER_SELECTOR).widget
    local function ChooseResource(value)
        selector:Click("LeftButton")
        Find(selector, value):Click("LeftButton")
        Ready()
    end
    ChooseResource("COMBO_POINTS")
    local prior, visit = M.GetPageHistoryState(), M.pageVisit
    assert(prior.previousPage == "home" and prior.nextPage == "profiles")
    OpenSlot("resources " .. slot, slot, true, "COMBO_POINTS", false)
    local after = M.GetPageHistoryState()
    assert(not M.pageHistoryAnchor and M.pageVisit == visit + 1, "hidden swatch retained a target or pending focus")
    assert(after.backCount == prior.backCount and after.forwardCount == prior.forwardCount, "hidden swatch changed history")
    assert(M.GoForwardPage() and M.activeKey == "profiles")
    assert(M.GoBackPage() and M.activeKey == "opt_colors" and not M.pageHistoryAnchor)
    assert(M.GoBackPage() and M.activeKey == "home")
    Ready()
    OpenSlot("combo points 4", 4, true, "COMBO_POINTS", true)
    local four = M.pageHistoryAnchor
    local function MissFromResults()
        local anchor, scroll = M.pageHistoryAnchor, M.scrollFrame:GetVerticalScroll()
        local state, forward = M.GetPageHistoryState(), M.pageForwardStack[1]
        assert(anchor and forward and state.forwardCount == 1 and scroll > 0)
        OpenHiddenResult(forward)
        local now = M.GetPageHistoryState()
        assert(M.activeKey == "opt_colors" and M.pageHistoryAnchor == anchor and M.scrollFrame:GetVerticalScroll() == scroll)
        assert(now.backCount == state.backCount and now.forwardCount == 1 and M.pageForwardStack[1] == forward)
        assert(now.canForward == state.canForward and M.pageHistoryForwardButton:IsEnabled() == now.canForward)
    end
    assert(mw:Select("profiles") and M.GoBackPage())
    Ready()
    MissFromResults()
    assert(M.GoForwardPage() and M.activeKey == "profiles" and M.GoBackPage() and M.pageHistoryAnchor == four)
    Ready()
    OpenSlot("combo points 5", 5, true, "COMBO_POINTS", true)
    local five = M.pageHistoryAnchor
    assert(four ~= five and M.GoBackPage() and M.pageHistoryAnchor == four)
    assert(M.GoForwardPage() and M.pageHistoryAnchor == five)
    Ready()
    OpenSlot(query, slot, true, token, true)
    local last = M.pageHistoryAnchor
    assert(M.GoBackPage() and M.pageHistoryAnchor == five)
    Ready()
    ChooseResource("COMBO_POINTS")
    assert(not M.pageHistoryForwardButton:IsEnabled() and not M.GetPageHistoryState().canForward)
    MissFromResults()
    Tab("unit", true, true)
    Tab("resources", true, false)
    local before = M.pageVisit
    assert(not M.GoForwardPage() and M.pageVisit == before and M.GetPageHistoryState().forwardCount == 1)
    ChooseResource(token)
    assert(M.pageHistoryForwardButton:IsEnabled() and M.GoForwardPage() and M.pageHistoryAnchor == last)
    Ready()
    -- Start a new history at the long resource, so Back has no older page to fall through to.
    M.pageBackStack = {}
    OpenSlot("resources 4", 4, true, token, true)
    ChooseResource("COMBO_POINTS")
    Tab("unit", true, false)
    Tab("resources", false, false)
    assert(not M.GoBackPage() and M.GetPageHistoryState().backCount == 1)
    ChooseResource(token)
    assert(M.pageHistoryBackButton:IsEnabled() and M.GoBackPage() and M.pageHistoryAnchor == last)
    Ready()
end
print("search_dropdown_identity_smoke " .. flavor .. " " .. locale .. ": stable name, exact identity, fresh choices")
