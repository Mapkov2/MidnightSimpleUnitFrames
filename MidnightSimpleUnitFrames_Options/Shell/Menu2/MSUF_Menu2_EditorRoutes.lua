-- Editor page keys: every page key the unit and group editors serve, and where each one opens.
-- No page body stands behind these keys. A descriptor keeps the page key, title and cache version for navigation and search.
-- A unit key also marks its hidden build as a copy-link page (PageLifecycle.BuildPageEntry).
--
-- The table below is the one place that says where a key lands and how a search result of its controls lands:
--   * where a key opens: EditorPilot.Navigate, PageLifecycle.SelectPage and the Edit Mode popups (SettingsWorkspace.OpenEditModeEditor);
--   * which scope a result of its controls lands on, and which controls land by a rule of their own (EditorPilot.RevealResult);
--   * which part the two aura workspace pages open.
-- EditorPilot holds no routing table of its own.
local _, MSUF = ...
local M = MSUF.MSUF2
local GroupPage = M.GroupPage
local Pilot = M.EditorPilot
local Flash, GROUPS = Pilot.Flash, Pilot.GROUP_SCOPES
local ALL_FRAMES, PLAYER, PRIORITY = "all frames", "player", "priority"
local Routes = {}
M.EditorRoutes = Routes

-- Page key -> its route:
--   owner, scope, part  M[owner].Open(scope, part) lands the key; a group key leaves the scope to the group editor
--   workspace           an aura workspace page opens this part on the unit tab (unit) or the group tab (group) that is showing
--   unaliased           the key is opened before the page aliases apply (party and raid are aliases of the group layout)
--   results             a search result of the page's controls: fixed = the scope every result lands on, none = the control's own
--                       scope (All frames without one); reveal = the page's own rule for its controls (Routes.Reveal)
local ROUTES = {}
local function Route(key, spec, route)
    M.RegisterEditorSource(key, spec)
    ROUTES[key] = route
end
-- Where a key lands: the owner's Open, with the scope and part its route names. nil for a key that opens no editor of its own.
function Routes.Target(page)
    local route = ROUTES[page]
    if route and route.owner then return M[route.owner].Open, route.scope, route.part end
end
function Routes.Open(page)
    local route = ROUTES[page]
    if not route then return end
    local workspace = route.workspace
    if workspace then return Pilot.OpenAuraWorkspace(workspace.unit, workspace.group) end
    local open, scope, part = Routes.Target(page)
    if open then return open(scope, part) end
end
function Routes.Unaliased(page)
    local route = ROUTES[page]
    return route ~= nil and route.unaliased == true
end
function Routes.Results(page)
    local route = ROUTES[page]
    return route and route.results
end
-- The aura workspace pages: the part each one opens on the unit tab and on the group tab. nil for any other key.
function Routes.Workspace(page)
    local route = ROUTES[page]
    return route and route.workspace
end

-- Result rules. Each reads the reveal state EditorPilot.RevealResult hands over (page, scope, control, kind and the exact target, plus
-- id, view and key: the control id, view value and saved key its row match looks for) and either lands the result and returns its
-- outcome, or rewrites the state and returns nil to leave the row match to RevealResult.
local function RevealOpacityColor(scope, kind, control)
    local ui = Pilot.Open(scope)
    local heading = kind == "health" and "Health bar" or "Power bar"
    -- A unit frame's home shows the link in the action strip of its bar's home.
    if ui and ui.homes then
        if not M.UnitEditorHomes.Open(ui, heading, ui.partByKey.Opacity) then return false end
        return Pilot.ShowHit(ui, control)
    end
    if not ui or not ui:SelectPart("Opacity", true, nil, "basics") then return false end
    ui.inspectorPanel:SetVerticalScroll(0)
    local link = ui.headingActions and ui.headingActions[heading]
    return Flash(link)
end
-- Keep the two unit-specific preview search links when their old gear buttons are absent.
-- The index builder derives the links from the same visible settings as the editor.
Routes.PreviewLinks = {
    uf_player = { id = "menu2.uf_player.unit.preview.handle.classpower.open_settings",
        target = "menu2.classpower.advanced.layout.enabled", page = "classpower", label = "Class resource" },
    uf_arena = { id = "menu2.uf_arena.unit.preview.handle.arenatrinket.open_settings",
        target = "menu2.uf_arena.unit.trinket.show", page = "uf_arena", label = "PvP Trinket" },
}
-- The other gear and reset buttons of the old previews open nothing in the editors: search leaves their index rows out.
function Routes.IsDeadPreviewButton(page, control)
    if not (control:find(".preview.handle.", 1, true) or control:find(".preview.selection.reset", 1, true)) then return false end
    local link = Routes.PreviewLinks[page]
    return M.editorSources[page] ~= nil and not (link and link.id == control)
end
local function RevealUnitResult(state)
    local page, scope, control, kind, exact = state.page, state.scope, state.control, state.kind, state.exact
    if not kind and not exact.settingKey then
        local link = Routes.PreviewLinks[page]
        if link and control == link.id then
            state.page, state.id = link.page, link.target
            return
        end
        local color = control:match("^menu2%." .. page .. "%.section%.transparency%.colors%.(%a+)$")
        if color == "health" or color == "resource" then return RevealOpacityColor(scope, color, control) end
    end
    if not kind and not exact.prepareValue then
        local lane = control:match("^menu2%." .. page .. "%.auras%.unit%-workspace%.lane%.(%a+)%.blacklist%.preset%-selection$")
        local item = control:match("^menu2%.uf_player%.auras%.custom%-container%.custom([123])%.reminder%.enchant%-item%.set$")
        local tool
        if (lane == "buff" or lane == "debuff") and not exact.settingKey then
            tool = lane .. "_blacklist"
        elseif item and scope == PLAYER and (not exact.settingKey or
            exact.settingKey == "auras3.customContainers.perUnit.player.items." .. item .. ".reminderEnchantItem") then
            tool = "custom" .. item .. "_whitelist"
        end
        if tool and M.AuraLists.Supports(scope, "Auras") then
            return M.AuraLists.OpenSetting(Pilot.Open(scope), { page = page, control = control,
                prepareKind = "unitAuraWorkspace", prepareValue = tool })
        end
    end
    if kind == "unitAuraWorkspace" then
        local lane = (exact.prepareValue or ""):match("^(%a+)_blacklist$")
        if lane == "buff" or lane == "debuff" then
            local prefix = "menu2." .. page .. ".auras.unit-workspace.lane." .. lane .. ".blacklist.add-"
            local action = control:sub(1, #prefix) == prefix and control:sub(#prefix + 1)
            if action == "manual" or action == "preset-set" or action == "preset-spell" then
                local unit = (scope == "boss" or scope == "arena") and scope .. "1" or scope
                local storage = "auras3.perUnit." .. unit .. ".blacklist." .. lane .. "s"
                if exact.settingKey and exact.settingKey ~= storage or not M.AuraLists.Supports(scope, "Auras") then return false end
                return M.AuraLists.OpenSetting(Pilot.Open(scope), { page = page, control = control, prepareKind = kind, prepareValue = exact.prepareValue })
            end
        end
    end
end
local function RevealPriorityControl(state)
    local control = state.control
    local isPinAction = control:match("%.pins%.clear_all$") or control:match("%.pins%.row%.")
    if control:match("%.binding%.capture$") or isPinAction then
        local ui = M.GroupEditor.Open("priority")
        if ui and ui.partByKey and ui.inspectedKey ~= "Whole group" then ui:SelectPart("Whole group", true) end
        return Flash(M.GroupEditor.PriorityTarget(ui, control))
    end
    local pageButton = control:match("%.pins%.page%.(next)$") or control:match("%.pins%.page%.(previous)$")
    if pageButton then
        local ui = M.GroupEditor.Open("priority")
        if ui and ui.partByKey and ui.inspectedKey ~= "Whole group" then ui:SelectPart("Whole group", true) end
        local pins = ui and ui.priorityTools and ui.priorityTools.pins
        return Flash(pins and (pageButton == "next" and pins.nextPage or pins.prevPage))
            or (pins ~= nil and ui.inspectedKey == "Whole group")
    end
end
-- The 7.0 spell card's add button is the "+" tile of the Spell indicators part's spell grid.
local function RevealGroupAuraResult(state)
    local lane = state.control:match("^menu2%.gf_auras%.auras%.group%-workspace%.lane%.(%a+)%.blacklist%.preset%-selection$")
    if state.control == "menu2.gf_auras.group.spell.custom.add" or ((lane == "buff" or lane == "debuff")
        and not state.kind and not state.view and not state.key and M.AuraLists.Supports(state.scope, "Auras")) then
        local ui = M.GroupEditor.Open(state.scope)
        return ui and M.AuraLists.OpenSetting(ui, { page = state.page, control = state.control }) or false
    end
    if state.key == "auras3.shared.animateNewIcons" or state.control:match("%.animate%-new%-icons$") then
        state.page, state.scope = "auras3_styling", ALL_FRAMES
        state.id = "menu2.auras3_styling.auras.style.appearance.buff.animate-new-icons"
        state.kind, state.view, state.key = "auraStyleContainer", "buff", "auras3.shared.animateNewIcons"
    end
end
local function RevealCastbarAction(part, control, scope)
    local ui = Pilot.Open(scope or ALL_FRAMES, part)
    if not ui then return false end
    local button = Pilot.ActionButton(ui, control)
    if button then
        ui.inspectorPanel:SetVerticalScroll(0)
        return Flash(button)
    end
    if ui.body:GetWidth() < 200 then return false, "layout" end
    return false
end
-- The timer bars are Player's (Player > Castbar): a result of theirs lands there whichever frame it names (an older one names All
-- frames or none). A row or saved key lands by Player's row match; the 7.0 timer chooser (timers.preview, timers.selected) on the
-- timer's switch, a timer's bar color on its dots.
local TIMERS = "^menu2%.opt%.castbar%.global%.timers%."
local function IsTimer(control, key)
    return control:find(TIMERS) ~= nil or type(key) == "string" and key:find("^general%.castbarTimers%.") ~= nil
end
-- The shared rows All frames does not list (EditorSpecs.HiddenOn) and the frame page each lives on: Focus > Castbar for the Focus
-- interrupt tracker, Player > Castbar for the GCD bar's anchor (the rest of the GCD bar is on both), Player > Buffs / Debuffs for
-- Blizzard's aura frames and the weapon enchants. false: the Cooldown Manager anchor is on every unit frame's Whole frame >
-- Position (EditorSpecs.AddCooldownAnchor), no one page.
local MOVED = {}
Routes.MovedFromAllFrames = MOVED
for _, control in ipairs(M.WordList [[
    enable.focus.kick.icon focus.kick.icon.height focus.kick.icon.width focus.kick.icon.anchor focus.kick.icon.offset.x focus.kick.icon.offset.y
    focus.kick.show.castbar reset.position text
]]) do MOVED["menu2.opt.castbar.global.focus.kick." .. control] = "focus" end
for _, control in ipairs(M.WordList "native-flow.weapon-enchants blizzard-aura-frames.hide-buffs blizzard-aura-frames.hide-debuffs") do
    MOVED["menu2.auras3_styling.auras.style.appearance." .. control] = PLAYER
end
MOVED["menu2.opt.castbar.global.gcd.gcd.bar.anchor"] = PLAYER
for _, unit in ipairs(M.WordList "arena boss pet") do MOVED["menu2.uf_" .. unit .. ".unit.anchoring.cooldown_manager"] = false end
local function MovedHome(control)
    local scope = MOVED[control]
    if scope and M.SupportsFrameScope(scope) then return scope end
end
-- The unit scope a search result of a page's control belongs to (search paths and EditorPilot's landing share this rule): Player for
-- the timer bars, the frame of a row that moved from All frames onto one frame page; nil for anything else.
function Routes.ResultHome(page, exact)
    if type(exact) ~= "table" then return nil end
    local control = exact.controlId or ""
    if IsTimer(control, exact.settingKey) then return PLAYER end
    local styled = M.UnitEditorAuraRows.AppearanceTarget(page or "", control, exact)
    return (MovedHome(styled or control))
end
-- The Cooldown Manager anchor is one global switch on every unit frame (Specs.AddCooldownAnchor), indexed under the catalog's alias
-- pages (MOVED false). A result of an alias, or one that names no frame, opens Player's Whole frame > Position, as the runtime
-- warning does; a frame's own row, or an alias of the frame the player is on, stays on that frame.
local COOLDOWN_ROWS = { ["general.anchorToCooldown"] = "cooldown_manager", ["general.cooldownAnchorPosition"] = "cooldown_alignment",
    ["general.cooldownAnchorLayoutY"] = "cooldown_origin" }
local function RevealCooldownAnchor(state)
    local row = state.control:match("^menu2%.uf_%a+%.unit%.anchoring%.(cooldown_%a+)$")
        or not state.control:find("^menu2%.uf_") and COOLDOWN_ROWS[state.key]
    if not row or not M.UnitPage.CooldownAnchorSupported() then return end
    local unit = state.page:match("^uf_(%a+)$")
    local editor = M.activeKey == "uf_editor" and M.cache.uf_editor and M.cache.uf_editor.editorUI
    local alias = unit and MOVED["menu2.uf_" .. unit .. ".unit.anchoring.cooldown_manager"] == false
    local scope = unit and (not alias or editor and editor.scope == unit) and unit or PLAYER
    state.page, state.scope, state.id = "uf_" .. scope, scope, "menu2.uf_" .. scope .. ".unit.anchoring." .. row
end
local function RevealTimerResult(state)
    local control, key = state.control, state.key
    if not IsTimer(control, key) then return end
    state.scope = PLAYER
    local id, color = control:match(TIMERS .. "(%a+)%."), control:find("%.colors$")
    if (id or key) and not color then return end
    local named = id or state.kind == "menuTab" and state.view or nil
    if named and not MSUF.TimerBars.IsAvailable(named) then return false end
    local part = M.TimerBarPreview.Part(named)
    local ui = part and Pilot.Open(PLAYER, part)
    local timer = ui and ui.partByKey[part]
    if not (timer and ui:Reveal(PLAYER, part, timer.presence)) then return false end
    return Pilot.ShowHit(ui, color and control or nil)
end
local function RevealCastbarResult(state)
    local timer = RevealTimerResult(state)
    if timer ~= nil then return timer end
    local moved = MovedHome(state.control)
    if moved then
        state.scope = moved
        return
    end
    if state.scope ~= ALL_FRAMES or state.exact.settingKey or state.kind then return end
    local part, scope = M.GlobalPage.EditorCastbarActionPart(state.control)
    if part then return RevealCastbarAction(part, state.control, scope) end
end
-- A shared aura appearance control lands on the Aura Style page's container it styles.
local function RevealAuraAppearance(state)
    local id, appearance = M.UnitEditorAuraRows.AppearanceTarget(state.page, state.control, state.exact)
    if id == false then return false end
    if id then state.page, state.id, state.kind, state.view = "auras3_styling", id, appearance and "auraStyleContainer", appearance end
    state.scope = MovedHome(state.id or "") or state.scope
end
local function RevealBarsResult(state)
    local scope, control = state.scope, state.control
    if control == "menu2.opt.bars.global.scope.overrides.reset" then
        local ui = Pilot.Open(ALL_FRAMES, "Health")
        return Flash(ui and ui.headerAction) or (ui ~= nil and ui.headerAction ~= nil)
    end
    -- Older search results indexed global shape presets by the unit they could restyle.
    if scope ~= ALL_FRAMES and (control:find(".global.rounded.", 1, true) or control:find(".global.slanted.", 1, true))
        and control ~= "menu2.opt.bars.global.slanted.direction" then
        if scope == PRIORITY then return false end
        local prefix = GROUPS[scope] and "gf_" .. scope or scope
        if state.key == prefix .. ".frameBarShape" and (control:match("%.slanted%.enabled$") or
            control:match("%.slanted%.apply%.preset$") or control == "menu2.opt.bars.global.slanted." .. (GROUPS[scope] and "groups" or "units")) then
            state.key = nil
        end
        scope = ALL_FRAMES
    end
    local fill = control:match("^menu2%.opt%.bars%.global%.power%.(%a+)%.fill$")
    if fill == "chunked" or fill == "smooth" then
        if scope == ALL_FRAMES then
            if state.exact.settingKey then return false end
            scope = PLAYER
        end
        state.page = GROUPS[scope] and "gf_layout" or "uf_" .. scope
        state.id = "menu2." .. state.page .. (GROUPS[scope] and ".group.field." or ".unit.power.") .. "power" .. fill .. "fill"
    end
    state.scope = scope
end
-- Detached and attached Player power text use the same delimiter field and choices.
local function RevealClassPowerResult(state)
    if state.control ~= "menu2.classpower.advanced.detached.power.text.sep" then return end
    if state.key ~= "player.powerTextSeparator" or state.kind and
        (state.kind ~= "classPowerWorkspace" or state.view ~= "power") then return false end
    state.page, state.id = "uf_player", "menu2.uf_player.unit.text.power.separator"
    state.kind, state.view = "menuTab", "power"
end
-- The page's own rule for a search result of its controls (nil when the page has none).
local function RevealCoreSpellRoute(state)
    local exact = state.exact
    if type(exact) ~= "table" then return nil end
    if exact._msufSpellAura then
        local ui = M.GroupEditor.Open(state.scope, "Spell indicators")
        if not ui then return false end
        if ui.currentRows and ui.currentRows.openDetails then ui.currentRows.openDetails["Edit Spell"] = true end
        local part = ui.partByKey and ui.partByKey["Spell indicators"]
        local gridKey
        for _, setting in ipairs(part and part.settings or {}) do
            if setting.control == "menu2.gf_auras.group.spell.tile.slot.1" then gridKey = setting.key break end
        end
        if gridKey then
            ui:Reveal(ui.scope, "Spell indicators", gridKey)
            if M.RunEntryRefreshers and M.cache and M.cache.gf_editor then
                M.RunEntryRefreshers(M.cache.gf_editor, { force = true })
            end
            local grid = ui.unitEditorWidgets and ui.unitEditorWidgets[gridKey]
            for _, tile in ipairs(grid and grid._tiles or {}) do
                if not tile._isAddTile and tile._auraName == exact._msufSpellAura and tile:IsVisible() then
                    return Flash(tile)
                end
            end
            if grid and grid:IsVisible() then return Flash(grid) end
        end
        return ui.inspectedKey == "Spell indicators"
    end
    if exact._msufCoreAuraList then
        return M.AuraLists.Open(state.scope, "Aura lists", exact._msufCoreAuraList) and true or false
    end
    if exact._msufCoreAuraPart then
        local editor = GROUPS[state.scope] and M.GroupEditor or Pilot
        local ui = editor.Open(state.scope, exact._msufCoreAuraPart)
        return ui and ui.inspectedKey == exact._msufCoreAuraPart or false
    end
    return nil
end
function Routes.Reveal(state)
    local spellRoute = RevealCoreSpellRoute(state)
    if spellRoute ~= nil then return spellRoute end
    if not state.exact.settingKey and (state.control == "menu2." .. state.page .. ".unit.status.section"
        or state.control == "menu2.gf_indicators.group.status.section." .. state.scope) then
        local editor = GROUPS[state.scope] and M.GroupEditor or Pilot
        local ui = editor.Open(state.scope, "Status icons")
        return ui and ui.inspectedKey == "Status icons" and (not ui.homes or Pilot.ShowHit(ui, nil, "Status icons")) or false
    end
    RevealCooldownAnchor(state)
    local results = Routes.Results(state.page)
    local rule = results and results.reveal
    if rule then return rule(state) end
end

local function RevealList(state)
    local lane, scope = state.exact.listLane, state.scope
    if not lane or not M.AuraLists.Supports(scope, "Auras") then return false end
    if lane ~= "buff" and lane ~= "debuff" and (GROUPS[scope] or not lane:match("^custom[1-4]$")) then return false end
    if state.kind or not state.control:find("^menu2%.aura_lists%.") then return false end
    if not M.AuraLists.Open(scope, nil, lane) then return false end
    local entry = M.cache.aura_lists
    if not entry or entry.listScope ~= scope or entry.listLane ~= lane then return false end
    for _, widget in ipairs(entry.searchWidgets) do
        if widget._msuf2RuntimeControlId == state.control and widget:IsVisible() then return Flash(widget) end
    end
    return false, "prerequisite"
end
Route("aura_lists", { title = "Aura lists", version = 2 }, { owner = "AuraLists", results = { reveal = RevealList } })
-- A unit key opens its own unit (EditorPilot.Navigate) and registers its copy link on its hidden build.
local UNIT_ROUTE = { results = { reveal = RevealUnitResult } }
for key, info in pairs(M.UnitPage.UNIT_PAGES) do
    Route(key, { title = info.title, version = 29, copyLink = true }, UNIT_ROUTE)
end
Route("opt_bars", { title = "MSUF Bars", version = 19 },
    { owner = "EditorPilot", scope = ALL_FRAMES, part = "Health", results = { reveal = RevealBarsResult } })
Route("opt_castbar", { title = "MSUF Castbar", version = 6 },
    { owner = "EditorPilot", scope = ALL_FRAMES, part = "Castbar", results = { reveal = RevealCastbarResult } })
-- The group views name the selected scope (and for the auras the lane and tool): each is a cached view of its own.
Route("gf_layout", { title = "MSUF Party/Raid Layout", version = 31, variantKey = GroupPage.CurrentScope,
    viewStateKeys = { gfScope = true } }, { owner = "GroupEditor" })
Route("gf_bars", { title = "MSUF Party/Raid Dispel highlight", version = 22 }, { owner = "GroupEditor", part = "Dispel" })
Route("gf_auras", { title = "MSUF Party/Raid Auras", version = 33, variantKey = GroupPage.AuraWorkspaceView,
    viewStateKeys = GroupPage.AURA_WORKSPACE_VIEW_STATE },
    { owner = "GroupEditor", part = "Auras", results = { reveal = RevealGroupAuraResult } })
Route("gf_indicators", { title = "MSUF Party/Raid Status and Indicators", version = 20 },
    { owner = "GroupEditor", part = "Status icons" })
Route("gf_priority", { title = "MSUF Priority Frames", version = 1 },
    { owner = "GroupEditor", scope = PRIORITY, results = { fixed = PRIORITY, reveal = RevealPriorityControl } })
Route("classpower", { title = "MSUF Class resource", version = 23 },
    { owner = "EditorPilot", scope = PLAYER, part = "Class resource", results = { fixed = PLAYER, reveal = RevealClassPowerResult } })
-- The aura pages need the aura model: without it their keys stay unregistered.
local AurasParts = M.AurasParts
if AurasParts then
    local CurrentAuraStyleContainer = AurasParts.CurrentAuraStyleContainer
    local AURA_RESULTS = { fixed = ALL_FRAMES, reveal = RevealAuraAppearance }
    Route("auras3_buffs", { title = "Global Aura Appearance: Buffs", version = 25 },
        { owner = "EditorPilot", scope = ALL_FRAMES, part = "Auras", results = AURA_RESULTS })
    Route("auras3_debuffs", { title = "Global Aura Appearance: Debuffs", version = 25 },
        { owner = "EditorPilot", scope = ALL_FRAMES, part = "Auras", results = AURA_RESULTS })
    -- Each container is a declared view: the Aura type selector shows its cached entry (spec.variantKey).
    Route("auras3_styling", { title = "Aura Style", version = 53,
        variantKey = function() return CurrentAuraStyleContainer("appearance") end,
        viewStateKeys = { auraStyleContainer = true, auraAppearanceContainer = true, auraStyleGFLane = true } },
        { owner = "EditorPilot", scope = ALL_FRAMES, part = "Auras", results = AURA_RESULTS })
end

-- Keys that are no editor source: the Fonts page only lets its search results pick a scope; party and raid open their group;
-- gf_editor is the group editor's own page; the two aura workspace pages open a part of whichever editor shows.
ROUTES.opt_fonts = { results = {} }
ROUTES.party = { owner = "GroupEditor", scope = "party", unaliased = true }
ROUTES.raid = { owner = "GroupEditor", scope = "raid", unaliased = true }
ROUTES.gf_editor = { owner = "GroupEditor" }
-- The old Custom page's Group Frames button is gone (Group Frames are in the frame list): an older result of it opens the group
-- editor's Auras, where the button led.
local function RevealGroupLink(state)
    if not state.control:find("%.moved%-page%.open%.gf%-auras$") then return end
    local ui = Routes.Open("gf_auras")
    return ui and ui.inspectedKey == "Auras" or false
end
ROUTES.auras3_custom = { workspace = { unit = "Custom container 1", group = "Spell indicators" },
    results = { fixed = ALL_FRAMES, reveal = RevealGroupLink } }
ROUTES.auras3_filters = { workspace = { unit = "Buffs", group = "Buffs" } }
Pilot.RegisterDefaultsPage()
