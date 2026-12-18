-- menu_editor_routes_smoke.lua <root> [flavor]
-- Every editor page key lands where it always did (Shell/Menu2/MSUF_Menu2_EditorRoutes.lua):
--   * the editor sources are exactly the unit pages plus the twelve shared keys, each with its title, version and view state keys;
--   * Navigate, SelectPage, MSUF2_Open and a search result without a target hand each key to the owner, scope and part of the
--     table below and return the owner's answer; party, raid, gf_editor and the two aura workspace pages land too;
--   * the Edit Mode cast popup and class resources request land where Navigate lands the same page (OpenEditModeEditor);
--   * a search result of a control reveals on the scope its page picks (RevealResult, one result per editor source);
--   * the pages' own result rules (Routes.Reveal) land their controls: the unit page's opacity and blacklist links, the priority
--     frames' edit mode and binding controls, the spell add button, the castbar timer actions, the shared aura appearance controls
--     and the bars page's shape presets and power fills;
--   * a unit page's hidden build registers its copy link, any other editor source's registers none;
--   * without the aura model the file still loads and registers every other key.
-- A dropped or changed route turns this red.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "opt_fonts" })
local M, MSUF, History = mw.M, mw.core, mw.core.History

local function Check(condition, message)
    if not condition then error("menu_editor_routes_smoke: " .. message, 2) end
    return condition
end

local ALL, UNIT_VERSION = "all frames", 29
local AURA_VIEW = { "auraAppearanceContainer", "auraStyleContainer", "auraStyleGFLane" }
-- Page key -> its descriptor (title, version, view state key names) and where it opens: M[owner].Open(scope, part).
-- A group key leaves the scope to the group editor.
local ROUTES = {
    opt_bars = { title = "MSUF Bars", version = 19, owner = "EditorPilot", scope = ALL, part = "Health" },
    opt_castbar = { title = "MSUF Castbar", version = 6, owner = "EditorPilot", scope = ALL, part = "Castbar" },
    classpower = { title = "MSUF Class resource", version = 23, owner = "EditorPilot", scope = "player", part = "Class resource" },
    auras3_buffs = { title = "Global Aura Appearance: Buffs", version = 25, owner = "EditorPilot", scope = ALL, part = "Auras" },
    auras3_debuffs = { title = "Global Aura Appearance: Debuffs", version = 25, owner = "EditorPilot", scope = ALL, part = "Auras" },
    auras3_styling = { title = "Aura Style", version = 53, views = AURA_VIEW, owner = "EditorPilot", scope = ALL, part = "Auras" },
    gf_layout = { title = "MSUF Party/Raid Layout", version = 31, views = { "gfScope" }, owner = "GroupEditor" },
    gf_bars = { title = "MSUF Party/Raid Dispel highlight", version = 22, owner = "GroupEditor", part = "Dispel" },
    gf_auras = { title = "MSUF Party/Raid Auras", version = 33, views = { "gfAuraLaneSelection", "gfAuraToolSelection", "gfScope" },
        owner = "GroupEditor", part = "Auras" },
    gf_indicators = { title = "MSUF Party/Raid Status and Indicators", version = 20, owner = "GroupEditor", part = "Status icons" },
    gf_priority = { title = "MSUF Priority Frames", version = 1, owner = "GroupEditor", scope = "priority" },
    aura_lists = { title = "Aura lists", version = 2, owner = "AuraLists" },
}
-- Keys that are no editor source and still open an editor (Navigate only): the two aura workspace pages open a part of the unit tab.
local UNLISTED = {
    party = { owner = "GroupEditor", scope = "party" },
    raid = { owner = "GroupEditor", scope = "raid" },
    gf_editor = { owner = "GroupEditor" },
    auras3_custom = { owner = "EditorPilot", scope = "player", part = "Custom container 1" },
    auras3_filters = { owner = "EditorPilot", scope = "player", part = "Buffs" },
}

local function Names(set)
    local names = {}
    for name in pairs(set or {}) do names[#names + 1] = name end
    table.sort(names)
    return table.concat(names, ",")
end

-- Section 1: the editor sources are exactly the expected keys, with the descriptor each one had.
local expected, unitOf = {}, {}
for key in pairs(ROUTES) do expected[key] = true end
for key, info in pairs(M.UnitPage.UNIT_PAGES) do
    expected[key] = true
    unitOf[key] = info.unit
end
for key, spec in pairs(M.editorSources) do
    Check(expected[key], "unexpected editor source " .. key)
    Check(M.PageDescriptor(key) == spec, key .. ": the page descriptor is not its editor source")
end
for key in pairs(expected) do
    local spec = Check(M.editorSources[key], "editor source missing: " .. key)
    local want = ROUTES[key] or { title = M.UnitPage.UNIT_PAGES[key].title, version = UNIT_VERSION, views = { "unitTexLayerSlot" } }
    Check(spec.title == want.title and spec.version == want.version, string.format("%s: title %q version %s, not %q %s", key,
        tostring(spec.title), tostring(spec.version), want.title, want.version))
    Check(rawget(M.pages, key) == nil, key .. " is also a navigation page")
    local views = want.views and table.concat(want.views, ",") or ""
    Check(Names(spec.viewStateKeys) == views, string.format("%s: view state keys %q, not %q", key, Names(spec.viewStateKeys), views))
    Check((type(spec.variantKey) == "function") == (views ~= ""), key .. ": view declaration changed")
end

-- Section 2: every entry point lands every key at its owner.
local calls
local stub -- the editor every recorder answers with while a result rule is checked (a bare table otherwise)
local function Recorder(owner)
    return function(scope, part)
        local call = { owner = owner, scope = scope, part = part, answer = stub or {} }
        calls[#calls + 1] = call
        return call.answer
    end
end
for _, owner in ipairs({ "EditorPilot", "GroupEditor", "AuraLists" }) do M[owner].Open = Recorder(owner) end
local function SameRoute(key, call, want)
    Check(call.owner == want.owner and call.scope == want.scope and call.part == want.part, string.format(
        "%s opened %s(%s, %s), not %s(%s, %s)", key, call.owner, tostring(call.scope), tostring(call.part),
        want.owner, tostring(want.scope), tostring(want.part)))
end
-- The entry points of a page key: the owner's answer comes back through the first two only.
local ENTRIES = {
    { name = "Navigate", answers = true, open = function(key) return M.EditorPilot.Navigate(key) end },
    { name = "SelectPage", answers = true, open = function(key) return M.SelectPage(key) end },
    { name = "MSUF2_Open", open = function(key) return mw.core.PublicGlobals.MSUF2_Open(key) end },
    { name = "OpenSearchTarget", open = function(key)
        local called, opened = M.SearchBridge.OpenSearchTarget(key, key)
        Check(called == true and opened == true, key .. ": a search result without a target did not open")
    end },
}
local function Land(key, want)
    for _, entry in ipairs(ENTRIES) do
        calls = {}
        local answer = entry.open(key)
        Check(#calls == 1, key .. " through " .. entry.name .. " opened " .. #calls .. " editors")
        SameRoute(key .. " through " .. entry.name, calls[1], want)
        if entry.answers then Check(answer == calls[1].answer, key .. " through " .. entry.name .. " lost the editor's answer") end
    end
end
for key, want in pairs(ROUTES) do Land(key, want) end
for key, unit in pairs(unitOf) do Land(key, { owner = "EditorPilot", scope = unit }) end
for key, want in pairs(UNLISTED) do
    calls = {}
    local answer = M.EditorPilot.Navigate(key)
    Check(#calls == 1 and answer == calls[1].answer, key .. " opened " .. #calls .. " editors")
    SameRoute(key, calls[1], want)
end
-- Explicit Party/Raid links must keep their scope before the generic group layout alias is applied.
for _, key in ipairs({ "auras3_custom", "auras3_filters", "party", "raid" }) do
    calls = {}
    local answer = M.SelectPage(key)
    Check(#calls == 1 and answer == calls[1].answer, key .. " through SelectPage opened " .. #calls .. " editors")
    SameRoute(key .. " through SelectPage", calls[1], UNLISTED[key])
end
for _, key in ipairs({ "opt_bars", "uf_player", "auras3_custom", "no_such_editor_page" }) do
    local workspace = M.EditorRoutes.Workspace(key)
    Check((workspace ~= nil) == (key == "auras3_custom"), key .. ": the workspace route is " .. tostring(workspace))
end
-- The aura workspace pages follow the group tab that is showing.
local activeKey, CurrentScope = M.activeKey, M.GroupEditor.CurrentScope
M.activeKey, M.GroupEditor.CurrentScope = "gf_editor", function() return "raid" end
for key, part in pairs({ auras3_custom = "Spell indicators", auras3_filters = "Buffs" }) do
    calls = {}
    M.EditorPilot.Navigate(key)
    Check(#calls == 1, key .. " on a group tab opened " .. #calls .. " editors")
    SameRoute(key .. " on a group tab", calls[1], { owner = "GroupEditor", scope = "raid", part = part })
end
M.activeKey, M.GroupEditor.CurrentScope = activeKey, CurrentScope
calls = {}
Check(M.EditorPilot.Navigate("no_such_editor_page") == nil and #calls == 0, "an unknown key opened an editor")
Check(M.EditorPilot.Navigate("opt_fonts") == nil and #calls == 0, "the Fonts page opened an editor")
-- The Edit Mode popups land on the routes too (SettingsWorkspace.OpenEditModeEditor, reached through MSUF_OpenPage): the cast popup
-- and the class resources request open what Navigate opens for the same page; another source or key keeps them out.
local EDIT_MODE = {
    opt_castbar = { lands = { source = "cast-popup" }, stays = { source = "unit-popup" } },
    classpower = { lands = { source = "unit-popup", key = "classpower" }, stays = { source = "unit-popup", key = "target" } },
}
local function EditMode(page, request)
    request.explicit, request.pageKey = true, page
    mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = request
    calls = {}
    return mw.core.PublicGlobals.MSUF_OpenPage(page)
end
for page, request in pairs(EDIT_MODE) do
    calls = {}
    M.EditorPilot.Navigate(page)
    local routed = Check(calls[1], page .. " opened no editor")
    Check(EditMode(page, request.lands) == true and request.lands.consumed == true, page .. ": the Edit Mode popup did not open the editor")
    Check(#calls == 1, page .. ": the Edit Mode popup opened " .. #calls .. " editors")
    SameRoute(page .. " Edit Mode popup", calls[1], routed)
    EditMode(page, request.stays)
    Check(not request.stays.consumed, page .. ": an Edit Mode request of another source or key landed")
end
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = nil

-- A sizing result stores the tier as its primary preparation. The editor row for
-- the chosen group's real setting may instead carry its group selector.
for _, example in ipairs({
    { field = "scaleat10", key = "gf_party.scaleAt10", tier = "tier10", tab = "party" },
    { field = "excludehiddengroups", key = "gf_raid.excludeHiddenGroups", tier = "general", tab = "raid" },
}) do
    local exact = { controlId = "menu2.gf_layout.group.field." .. example.field, settingKey = example.key,
        prepareKind = "groupSizingTab", prepareValue = example.tier }
    calls = {}
    M.EditorPilot.RevealResult("gf_layout", exact)
    Check(#calls == 1 and calls[1].owner == "GroupEditor" and calls[1].scope == example.tab,
        "an exact sizing result failed to reach " .. example.key)
    exact.prepareValue = "tier40"
    calls = {}
    M.EditorPilot.RevealResult("gf_layout", exact)
    Check(#calls == 0, "a sizing result accepted the wrong tier for " .. example.key)
end

-- Detached player power text now shares its delimiter with the native Player Power Text control.
local oldDelimiter = { controlId = "menu2.classpower.advanced.detached.power.text.sep",
    settingKey = "player.powerTextSeparator", prepareKind = "classPowerWorkspace", prepareValue = "power" }
calls = {}
M.EditorPilot.RevealResult("classpower", oldDelimiter)
Check(#calls == 1 and calls[1].owner == "EditorPilot" and calls[1].scope == "player",
    "the detached power delimiter search result missed the Player editor")
oldDelimiter.settingKey = "player.textSeparator"
calls = {}
M.EditorPilot.RevealResult("classpower", oldDelimiter)
Check(#calls == 0, "the detached power delimiter accepted the health text setting")

-- Section 3: a search result of a control reveals on the scope its page picks. The first row of each editor source's page opens the
-- editor tab it was found on, except for unit pages and fixed owners. Detached Width mode is also offered
-- locally on other units, but a search result from Class Resources always opens its Player owner.
local function Tabs(moduleName, tabs)
    local mod = M.EditorShell.Module(moduleName)
    return function(page)
        for _, tab in ipairs(tabs) do
            for _, part in ipairs(mod.adapter.Parts(tab)) do
                for _, row in ipairs(part.settings) do
                    if row.page == page and row.control and not row.ownLookCopy then
                        coroutine.yield(tab, row)
                    elseif row.aliases and not row.ownLookCopy then
                        local prefix = "menu2." .. page .. "."
                        for _, alias in ipairs(row.aliases) do
                            if alias:sub(1, #prefix) == prefix then coroutine.yield(tab, { control = alias, savedKey = row.savedKey }) end
                        end
                    end
                end
            end
        end
    end
end
local unitTabs, groupTabs = {}, {}
for _, unit in pairs(unitOf) do unitTabs[#unitTabs + 1] = unit end
table.sort(unitTabs)
for scope in pairs(M.EditorShell.Module("groupframes").spec.scopeLabels) do groupTabs[#groupTabs + 1] = scope end
table.sort(groupTabs)
local scanners = {
    { Tabs("unitframes", unitTabs), "EditorPilot", function(p) return unitOf[p] ~= nil or p == "classpower" end },
    { Tabs("framedefaults", { ALL }), "EditorPilot", function(p) return unitOf[p] == nil and p ~= "classpower" end },
    { Tabs("groupframes", groupTabs), "GroupEditor" },
}
local function RevealOne(page)
    for _, scanner in ipairs(scanners) do
        if not scanner[3] or scanner[3](page) then
            local rows = coroutine.wrap(function() scanner[1](page) end)
            for tab, row in rows do
                calls = {}
                M.EditorPilot.RevealResult(page, { controlId = row.control, settingKey = row.savedKey })
                if #calls == 1 then
                    local scope = page == "classpower" and "player" or unitOf[page] or tab
                    SameRoute(page .. " result " .. row.control, calls[1], { owner = scanner[2], scope = scope })
                    return true
                end
            end
        end
    end
    return false
end
-- The Fonts page is no editor source, but its results pick a scope the same way.
local resultPages, noRows = { opt_fonts = true }, {}
for key in pairs(expected) do resultPages[key] = true end
for key in pairs(resultPages) do
    if not RevealOne(key) then noRows[#noRows + 1] = key end
end
table.sort(noRows)
Check(table.concat(noRows, ",") == "aura_lists", "no result reveals for: " .. table.concat(noRows, ","))

-- Section 3b: the result rules of the routes (EditorRoutes.Reveal). The editors answer with a stub that records what a rule asks of
-- them, so each check sees the rule itself: the editor it opened, the widget it flashed, the list setting it handed over.
local function Shown() return { IsVisible = function() return true end } end
local function StubUI()
    local ui = { actionButtons = {}, scrolled = 0, castPreview = { typeButton = Shown() }, body = { GetWidth = function() return 100 end },
        headingActions = { ["Health bar"] = Shown(), ["Power bar"] = Shown() } }
    ui.inspectorPanel = { SetVerticalScroll = function() ui.scrolled = ui.scrolled + 1 end }
    function ui.SelectPart(_, ...)
        ui.selected = { ... }
        return true
    end
    return ui
end
local flashed, listed, targeted, asked = {}
local PlayNeonFlash, OpenSetting, PriorityTarget = M.Theme.PlayNeonFlash, M.AuraLists.OpenSetting, M.GroupEditor.PriorityTarget
local ActionPart, gfScope = M.GlobalPage.EditorCastbarActionPart, M.gfScope
M.Theme.PlayNeonFlash = function(widget) flashed[#flashed + 1] = widget end
M.AuraLists.OpenSetting = function(ui, setting)
    listed = { ui = ui, setting = setting }
    return "listed"
end
M.GroupEditor.PriorityTarget = function(ui, control)
    targeted = { ui = ui, control = control }
    return Shown()
end
M.GlobalPage.EditorCastbarActionPart = function(control)
    asked = { control = control }
    return "Castbar part"
end
stub = StubUI()
-- One result: the outcome and the reason, with the editors it opened in calls.
local function Result(page, exact)
    calls, flashed, listed, targeted, asked = {}, {}, nil, nil, nil
    return M.EditorPilot.RevealResult(page, exact)
end
local function Opened(label, owner, scope, part)
    Check(#calls == 1, string.format("%s opened %d editors", label, #calls))
    SameRoute(label, calls[1], { owner = owner, scope = scope, part = part })
end

-- A unit page's own controls: the Opacity part's color links flash their heading; a blacklist add button opens the unit's aura list.
for color, heading in pairs({ health = "Health bar", resource = "Power bar" }) do
    local landed = Result("uf_player", { controlId = "menu2.uf_player.section.transparency.colors." .. color })
    Check(landed == true and flashed[1] == stub.headingActions[heading], "the " .. color .. " opacity link did not flash " .. heading)
    Opened("the " .. color .. " opacity link", "EditorPilot", "player")
    Check(stub.selected[1] == "Opacity" and stub.selected[4] == "basics", "the " .. color .. " opacity link opened another part")
end
local ADD = "menu2.uf_player.auras.unit-workspace.lane.buff.blacklist.add-"
local blacklist = { prepareKind = "unitAuraWorkspace", prepareValue = "buff_blacklist" }
for _, action in ipairs({ "manual", "preset-set", "preset-spell" }) do
    blacklist.controlId = ADD .. action
    Check(Result("uf_player", blacklist) == "listed" and listed.ui == stub and listed.setting.page == "uf_player"
        and listed.setting.control == ADD .. action and listed.setting.prepareKind == "unitAuraWorkspace"
        and listed.setting.prepareValue == "buff_blacklist", "the blacklist " .. action .. " button did not reach the unit's aura list")
    Opened("the blacklist " .. action .. " button", "EditorPilot", "player")
end
blacklist.controlId = ADD .. "manual"
blacklist.settingKey = "auras3.perUnit.player.blacklist.buffs"
Check(Result("uf_player", blacklist) == "listed", "the blacklist add button with its own list key")
blacklist.settingKey = "auras3.perUnit.player.blacklist.debuffs"
Check(Result("uf_player", blacklist) == false and listed == nil, "the blacklist add button took another list's key")

-- The priority frames' binding control flashes the priority editor's own target.
local BINDING = "menu2.gf_priority.priority.frame.binding.capture"
Check(Result("gf_priority", { controlId = BINDING }) == true and targeted.ui == stub and targeted.control == BINDING,
    "the priority binding control did not reach the priority editor's target")
Opened("the priority binding control", "GroupEditor", "priority")
-- UX12 D2: the Priority panel's Edit Mode button is gone, so its old control has no edit target there either.
for _, suffix in ipairs({ "other", "open_edit_mode" }) do
    Result("gf_priority", { controlId = "menu2.gf_priority.priority.frame." .. suffix })
    Check(targeted == nil, "a priority control without an edit target reached the priority editor's target: " .. suffix)
end

-- The spell add button hands the group's spell grid to the aura lists.
local SPELL_ADD = "menu2.gf_auras.group.spell.custom.add"
M.gfScope = "raid"
Check(Result("gf_auras", { controlId = SPELL_ADD }) == "listed" and listed.ui == stub and listed.setting.page == "gf_auras"
    and listed.setting.control == SPELL_ADD, "the spell add button did not reach the spell grid")
Opened("the spell add button", "GroupEditor", "raid")

-- A castbar action of All frames flashes its own button; without it a narrow editor waits for its layout. A saved key or another
-- view never takes the action rule.
local KICK = "menu2.opt.castbar.global.focus.kick.preview"
local button = Shown()
button.action, button.IsShown = { control = KICK }, button.IsVisible
stub.actionButtons, stub.scrolled = { button }, 0
Check(Result("opt_castbar", { controlId = KICK }) == true and asked.control == KICK and flashed[1] == button and stub.scrolled == 1,
    "a castbar action did not flash its button")
Opened("a castbar action", "EditorPilot", ALL, "Castbar part")
stub.actionButtons = {}
local landed, why = Result("opt_castbar", { controlId = KICK })
Check(landed == false and why == "layout", "a castbar action without its button answered " .. tostring(why))
Result("opt_castbar", { controlId = KICK, settingKey = "castbar.kickPreview" })
Check(asked == nil, "a castbar result with a saved key took the action rule")
Result("opt_castbar", { controlId = KICK, prepareKind = "menuSection" })
Check(asked == nil, "a castbar result of another view took the action rule")

-- The timer bars are Player's (Player > Castbar): their results land there whichever frame they name, and never ask the All frames
-- action rule. The 7.0 timer chooser (timers.preview, timers.selected) reveals the named or the first timer's switch, a timer's
-- bar color flashes its dots, a row or a saved key reveals Player's own row.
local TIMERS, Bars = "menu2.opt.castbar.global.timers.", MSUF.TimerBars
local ids = {}
for _, id in ipairs(Bars.Order) do if Bars.IsAvailable(id) then ids[#ids + 1] = id end end
stub.columns, stub.partByKey, stub.unitEditorWidgets, stub.scope, stub.mod = {}, {}, {}, "player", { adapter = {} }
function stub.Reveal(ui, scope, part, setting)
    ui.revealed, ui.inspectedSetting = { scope = scope, part = part, setting = setting }, setting
    return true
end
for _, id in ipairs(Bars.Order) do
    local presence = { key = "timer:" .. id .. ":enabled" }
    stub.partByKey["timer:" .. id], stub.unitEditorWidgets[presence.key] = { key = "timer:" .. id, presence = presence }, Shown()
end
local function Revealed(label, id, field)
    local revealed, part = stub.revealed or {}, "timer:" .. id
    local setting = revealed.setting or {}
    Check(revealed.scope == "player" and revealed.part == part and asked == nil
        and (field and setting.savedKey == "general.castbarTimers." .. id .. "." .. field or not field and setting == stub.partByKey[part].presence),
        string.format("%s revealed %s %s %s, not Player's %s", label, tostring(revealed.scope), tostring(revealed.part),
            tostring(setting.savedKey or setting.key), field or "switch"))
end
if ids[1] then
    local first, last = ids[1], ids[#ids]
    stub.revealed = nil
    Check(Result("opt_castbar", { controlId = TIMERS .. "preview" }) == true and flashed[1] == stub.unitEditorWidgets["timer:" .. first .. ":enabled"],
        "the castbar timer preview did not flash the first timer's switch")
    Revealed("the castbar timer preview", first)
    Opened("the castbar timer preview", "EditorPilot", "player", "timer:" .. first)
    stub.revealed = nil
    Check(Result("opt_castbar", { controlId = TIMERS .. "selected", prepareKind = "menuTab", prepareValue = last }) == true,
        "the castbar timer selector did not land")
    Revealed("the castbar timer selector", last)
    Opened("the castbar timer selector", "EditorPilot", "player", "timer:" .. last)
    local dots = Shown()
    dots.action, dots.IsShown = { control = TIMERS .. last .. ".colors" }, dots.IsVisible
    stub.actionButtons, stub.revealed = { dots }, nil
    Check(Result("opt_castbar", { controlId = TIMERS .. last .. ".colors" }) == true and flashed[1] == dots,
        "a timer's bar color did not flash its dots")
    Revealed("a timer's bar color", last)
    Opened("a timer's bar color", "EditorPilot", "player", "timer:" .. last)
    stub.actionButtons = {}
    Check(Result("opt_castbar", { controlId = TIMERS .. last .. ".colors" }) == false, "a timer's bar color without its dots landed")
    -- A row (the changelog's Timer Bars link names no frame) and a saved key alone open Player and reveal its row.
    for _, exact in ipairs({ { controlId = TIMERS .. first .. ".enabled", sectionId = "timer_bars", prepareKind = "menuTab", prepareValue = first },
        { controlId = TIMERS .. first .. ".x", settingKey = "general.castbarTimers." .. first .. ".x" },
        { settingKey = "general.castbarTimers." .. first .. ".x" } }) do
        stub.revealed = nil
        Result("opt_castbar", exact)
        local label = "the timer result " .. tostring(exact.controlId or exact.settingKey)
        Revealed(label, first, exact.controlId and exact.controlId:match("enabled$") and "enabled" or "x")
        Opened(label, "EditorPilot", "player")
    end
end
Result("opt_castbar", { controlId = TIMERS .. "selected", prepareKind = "menuTab", prepareValue = "mirror" })
Check(#calls == 0 and asked == nil, "a timer this client has not opened " .. #calls .. " editors")
stub.columns, stub.partByKey, stub.unitEditorWidgets, stub.scope, stub.mod, stub.Reveal = nil, nil, nil, nil, nil, nil
stub.revealed, stub.inspectedSetting = nil, nil

-- A shared aura appearance control lands on the Aura Style page's container it styles.
local STYLE = "menu2.auras3_styling.auras.style."
Result("auras3_buffs", { controlId = "menu2.auras3_buffs.auras.style.lane.buff.auras3-icon-shape" })
Opened("the Buffs page's icon shape", "EditorPilot", ALL)
Result("auras3_styling", { controlId = STYLE .. "appearance.icon-style.styleborderenabled" })
Opened("an icon style of the Aura Style page", "EditorPilot", ALL)
Result("auras3_buffs", { controlId = "menu2.auras3_buffs.auras.style.appearance.blizzard-aura-frames.hide-buffs",
    prepareKind = "auraStyleContainer", prepareValue = "debuff" })
Check(#calls == 0, "a Buffs control of the Debuffs container opened " .. #calls .. " editors")
Result("auras3_styling", { controlId = STYLE .. "appearance.blizzard-aura-frames.hide-buffs", prepareKind = "barsScope", prepareValue = ALL })
Check(#calls == 0, "an aura appearance control of another view opened " .. #calls .. " editors")

-- The bars page: an older shape preset result lands on the shared layer; a power fill lands on the unit's or group's own switch.
local SLANTED = "menu2.opt.bars.global.slanted.enabled"
for _, key in ipairs({ "target.frameBarShape", "gf_party.frameBarShape" }) do
    Result("opt_bars", { controlId = SLANTED, settingKey = key })
    Opened("the shape preset of " .. key, "EditorPilot", ALL)
end
Result("opt_bars", { controlId = SLANTED, settingKey = "gf_priority.frameBarShape" })
Check(#calls == 0, "the shape preset of the priority frames opened " .. #calls .. " editors")
for fill, field in pairs({ smooth = "powerSmoothFill", chunked = "powerChunkedFill" }) do
    local control = "menu2.opt.bars.global.power." .. fill .. ".fill"
    Result("opt_bars", { controlId = control })
    Opened("the " .. fill .. " power fill of the shared layer", "EditorPilot", "player")
    Result("opt_bars", { controlId = control, settingKey = "gf_party." .. field })
    Opened("the " .. fill .. " power fill of party", "GroupEditor", "party")
end

stub, M.gfScope = nil, gfScope
M.Theme.PlayNeonFlash, M.AuraLists.OpenSetting, M.GroupEditor.PriorityTarget = PlayNeonFlash, OpenSetting, PriorityTarget
M.GlobalPage.EditorCastbarActionPart = ActionPart

-- Section 4: the hidden build of an editor source (generators and tests build it) registers a unit page's copy link only.
local registered = {}
local Register = M.RegisterVirtualRuntimeControl
M.RegisterVirtualRuntimeControl = function(record, source)
    registered[#registered + 1] = record
    return Register(record, source)
end
local copyLinks = 0
for key in pairs(expected) do
    registered = {}
    local entry = Check(M.BuildPageEntry(key, true), key .. ": the hidden build refused")
    Check(entry.hiddenBuild == true, key .. ": not a hidden build")
    local unit = History.UnitByPage[key]
    Check(#registered == (unit and 1 or 0), key .. " registered " .. #registered .. " copy links")
    if unit then
        local id = "menu2." .. key .. ".unit.copy.open"
        Check(registered[1].controlId == id and registered[1].pageKey == key, key .. ": copy link " .. tostring(registered[1].controlId))
        copyLinks = copyLinks + 1
    end
end
M.RegisterVirtualRuntimeControl = Register
Check(copyLinks > 0, "no unit page registered a copy link")
Check(M.BuildPageEntry("opt_fonts") ~= nil, "a navigation page no longer builds")

-- Section 5: without the aura model the file still loads; only the three aura keys stay unregistered.
local routes, AurasParts, sources = M.EditorRoutes, M.AurasParts, {}
for key, spec in pairs(M.editorSources) do sources[key] = spec end
M.AurasParts = nil
for key in pairs(sources) do if key:match("^auras3_") then M.editorSources[key] = nil end end
local loaded, why = mw.world:LoadFile(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_EditorRoutes.lua",
    "MidnightSimpleUnitFrames_Options", MSUF)
local missing = {}
for key in pairs(sources) do if not M.editorSources[key] then missing[#missing + 1] = key end end
table.sort(missing)
for key in pairs(M.editorSources) do M.editorSources[key] = nil end
for key, spec in pairs(sources) do M.editorSources[key] = spec end
M.EditorRoutes, M.AurasParts = routes, AurasParts
Check(loaded, "the routes file does not load without the aura model: " .. tostring(why))
Check(table.concat(missing, ",") == "auras3_buffs,auras3_debuffs,auras3_styling",
    "without the aura model these keys went missing: " .. table.concat(missing, ","))

local count = 0
for _ in pairs(expected) do count = count + 1 end
print(string.format("menu_editor_routes_smoke: ok (%s, %d editor pages: descriptors, routes, results and hidden builds)", flavor, count))
