-- menu_7_parity_smoke.lua <root> <client> [report]
-- No feature of the shipped 7.0 menu may be missing from the 8.0 menu. The fixture tools/fixtures/menu-7-parity/manifest.tsv
-- lists every control a player reaches in 7.0 per client and frame scope (tools/menu_7_parity_fixture.py). This test builds
-- what a player reaches in 8.0 on this client: every part of every scope tab of the unit and group editors (the editors' own
-- Parts, so catalog rows and editor-only rows alike, and whatever a part registers when it is opened), the aura-list tool,
-- and every control of the pages 8.0 keeps. A 7.0 control is kept when 8.0 offers the same control on the same scope, or
-- other controls there that write the same saved keys. The same key in another scope does not count. A button is one write:
-- it is kept as that button, or by one control that writes all of its keys. A control of a page 8.0 keeps is kept only on
-- that page or in the editor. exceptions.tsv holds the removals the owner approved, each with the quoted decision (and, where
-- the control stays reachable in another place, the route to it), and the controls 8.0 replaced, each with the route to the
-- same destination that this test walks.
-- "report" also prints the kept-by-another-control, renamed and not-compared lists.
local observe = ...
if type(observe) ~= "table" then observe = nil end
local root = assert(observe and observe.root or arg[1], "root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = observe and observe.flavor or arg[2] or "Mainline"
local report = arg[3] == "report"
local FIXTURE = root .. "/tools/fixtures/menu-7-parity/"
local CLIENT_BITS = { Mainline = 1, Forever = 2, Vanilla = 4, TBC = 8, Mists = 16 }
local CLIENT_BIT = assert(CLIENT_BITS[flavor], "unknown client " .. flavor)
local GLOBAL = "all frames"

local function Lines(name)
    local handle = assert(io.open(FIXTURE .. name, "rb"))
    local text = handle:read("*a"):gsub("\r\n", "\n")
    handle:close()
    return text:gmatch("[^\n]+")
end
-- A declared id without its filing prefix and without the collision suffix the build order gives a repeated id.
local function BareId(id) return (id:gsub("^schema:[^:]*:", ""):gsub("~%x%x%x%x%x%x%x%x$", "")) end

-- 1. The 7.0 side: this client's rows of the committed manifest.
local function LoadManifest()
    local rows, source = {}, nil
    for line in Lines("manifest.tsv") do
        if line:sub(1, 1) == "#" then
            source = source or line:match("^# source\t(.+)$")
        else
            local mask, scope, page, class, kind, control, keys, action, label =
                line:match("^(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            assert(mask, "malformed manifest line: " .. line)
            if math.floor(tonumber(mask) / CLIENT_BIT) % 2 == 1 then
                local row = { scope = scope, page = page, class = class, kind = kind, control = BareId(control), keys = {},
                    action = action, label = label, line = table.concat({ scope, page, kind, control, keys, label }, "\t") }
                for key in keys:gmatch("[^|]+") do row.keys[#row.keys + 1] = key end
                rows[#rows + 1] = row
            end
        end
    end
    assert(source and #rows > 0, "the 7.0 manifest holds no row for " .. flavor)
    return rows, source
end
local manifest, provenance = LoadManifest()

-- 2. The 8.0 side.
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { open = false, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        World.InstallColorSelect(world)
        if world.client.isClassic then world.env.GetPetExperience = function() return 0, 100 end end
    end })
local M, env, core = mw.M, mw.env, mw.core
if observe then observe.start(M) end
-- The 7.0 manifest records the regular Dashboard after the first-run choice.
core.FirstLoad6:Dismiss("existing_installation")
local Specs, Schema, Records = M.EditorSpecs, M.ControlSchema, M.RuntimeControlCatalog
-- The manifest was built on a client that can drive a GCD bar: 7.0's index build gives every client the probe's API and
-- lets the client's own probe drop the rows in game (.github/scripts/search_static_index_project.lua). The same here.
rawset(env, "C_Spell", rawget(env, "C_Spell") or {})
rawset(env.C_Spell, "GetSpellCooldownDuration", rawget(env.C_Spell, "GetSpellCooldownDuration") or function() return 0 end)
-- The other probes behind 7.0 rows the manifest lists, which 7.0 and 8.0 ask through the same runtime functions: on WoW
-- Forever the GCD spell in the client's spell data (MSUF_CastbarGCD.lua), and the mana regeneration timers of Classic Era,
-- TBC and WoW Forever, which need C_DurationUtil.CreateDuration (MSUF_CP_ManaExtras.lua). Every client has that API, so the
-- 7.0 index build stubs it; this world has no working one, so the timers answer from the client alone.
local GCD_SPELL_ID = 61304
rawset(env.C_Spell, "DoesSpellExist", rawget(env.C_Spell, "DoesSpellExist") or function(id) return id == GCD_SPELL_ID end)
core.CPBuilders.ManaRegenTimersSupported = function()
    return core.Client.IsVanilla == true or core.Client.IsTBC == true or core.Client.IsForever == true
end
local function Settle()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("timers did not settle")
end
-- A widget that declares itself is a control of the page or the editor part that builds it, with or without a search record.
local declared = {}
for _, name in ipairs({ "Bind", "Custom" }) do
    local original = Schema[name]
    Schema[name] = function(a, b, c)
        local result = original(a, b, c)
        local widget = name == "Bind" and b or a
        declared[#declared + 1] = { widget = widget, page = name == "Bind" and a and a.key or M.PageKeyForWidget(widget) or M.activeKey }
        return result
    end
end

-- ids[scope][control] = label: the controls of an editor scope tab, of a kept page ("page:<key>"), and of any of them ("*").
-- tails[scope][id tail]: a control an editor surface builds itself is filed under that surface ("menu2.gf_editor.<tail>"),
-- where 7.0 filed it under the frame's page ("menu2.gf_priority.<tail>").
-- writers[saved key or key pattern][control object] = at: the writes offered, at = the editor scope tab or "page:<key>".
-- actions[action key][control object] = at: the commands offered.
-- parts[scope][part key][control]: the parts of an editor scope tab and the controls each one builds.
local ids, tails, writers, actions, parts = { ["*"] = {} }, { ["*"] = {} }, {}, {}, {}
local unbuilt, scopesOf, surfaces = {}, {}, { aura_lists = true }
local function Member(scope, part, control)
    parts[scope] = parts[scope] or {}
    parts[scope][part] = parts[scope][part] or {}
    if control then parts[scope][part][BareId(control)] = true end
end
local function ScopeOfKey(key)
    local head = key:match("^[^.]+")
    if head:find("^gf_") then return head:sub(4) end
    local unit = key:match("^auras3%.perUnit%.(%a+)%d*%.") or key:match("^auras3%.customContainers%.perUnit%.(%a+)%d*%.") or head
    return M.editorSources["uf_" .. unit] and unit or GLOBAL
end
local function Offer(scope, control, label, where)
    control, label = BareId(control), type(label) == "string" and label or ""
    ids[scope] = ids[scope] or {}
    ids[scope][control], ids["*"][control] = label, label
    if where ~= "editor" then return end
    scopesOf[control] = scopesOf[control] or {}
    scopesOf[control][scope] = true
    local surface, tail = control:match("^menu2%.([^.]+)%.(.+)$")
    if surfaces[surface] then
        tails[scope] = tails[scope] or {}
        tails[scope][tail], tails["*"][tail] = label, label
    end
end
local function Writes(at, key, writer)
    if type(key) ~= "string" or key == "" then return end
    writers[key] = writers[key] or {}
    writers[key][writer] = at
end
local function Acts(at, action, writer)
    if type(action) ~= "string" or action == "" then return end
    actions[action] = actions[action] or {}
    actions[action][writer] = at
end
local function SpecWrites(at, spec, writer)
    local setting = spec and spec.setting
    if type(setting) == "string" then setting = { keys = { setting } } end
    for _, list in ipairs({ setting and setting.keys or false, setting and setting.patterns or false }) do
        for _, key in ipairs(type(list) == "table" and list or {}) do Writes(at, key, writer) end
    end
    Acts(at, spec and spec.actionKey, writer)
end
-- What was declared since the last call: to the page that built it, or to the editor scope and part that are open.
local function Declared(scope, part)
    for _, entry in ipairs(declared) do
        local widget = entry.widget
        local spec, record = widget._msuf2ControlSchema, Records.GetForWidget(widget)
        local where = scope and "editor" or entry.page and "page:" .. entry.page
        if spec and spec.id and where then
            if observe then observe.widget(scope, part, widget, record, spec, entry.page) end
            if part then Member(scope, part, spec.id) end
            Offer(scope or where, spec.id, record and record.label or spec.labelKey, where)
            Writes(scope or where, record and record.settingKey, widget)
            Acts(scope or where, record and record.actionKey, widget)
            SpecWrites(scope or where, spec, widget)
        end
    end
    declared = {}
end
local function Records_(scope)
    for _, record in ipairs(Records.GetRecords()) do
        local raw = Records.Get(record.controlId)
        local where = scope and surfaces[record.pageKey] and "editor" or "page:" .. record.pageKey
        local at = where == "editor" and scope or "page:" .. record.pageKey
        Offer(at, record.controlId, record.label, where)
        Writes(at, record.settingKey, raw)
        Acts(at, record.actionKey, raw)
        SpecWrites(at, raw and raw.widget and raw.widget._msuf2ControlSchema, raw)
    end
end

assert(mw:OpenNativePage("home") ~= false, "the menu did not open")
Settle()
-- The minimized bar holds controls of its own.
M.MinimizeSlashMenuWindow(M.frame)
M.RestoreSlashMenuWindow(M.frame)
Settle()
Declared()

-- rows = true: also open every part as a click on it does, and the aura-list tool on each of its lists.
local function WalkEditor(ui, rows)
    local adapter = ui.mod.adapter
    surfaces[ui.ctx.key] = true
    for _, tab in ipairs(adapter.ScopeTabs()) do
        local scope = tab.value
        if not tab.page and (ui.scope == scope or ui:SetScope(scope)) then
            Settle()
            for _, part in ipairs(adapter.Parts(scope)) do
                Member(scope, part.key)
                for _, s in ipairs(part.settings) do
                    local built = (not adapter.IsAvailable or adapter.IsAvailable(s, scope)) and (s.ephemeral or s.kind == "tool"
                        or Specs.Row(s, Specs.ScopeOf(ui, s)) ~= nil)
                    if built and s.control then
                        if observe then observe.row(ui, part, s) end
                        unbuilt[scope .. "\t" .. BareId(s.control)] = nil
                        Member(scope, part.key, s.control)
                        Offer(scope, s.control, s.label, "editor")
                        for _, alias in ipairs(s.aliases or {}) do Offer(scope, alias, s.label, "editor") end
                        -- The switch that frees the row from All frames is written with it (UnitEditorOverrides.lua).
                        local flag = s.ownerFlag and s.savedKey and s.savedKey:match("^[^.]+") .. "." .. s.ownerFlag
                        for _, key in ipairs({ s.savedKey or false, s.companionKey or false, flag or false }) do
                            if key then
                                -- A companion tab (Pet Frames) edits its owner group's keys.
                                local owner = key:sub(1, 1) ~= "^" and ScopeOfKey(key) or scope
                                if owner ~= scope then Offer(owner, s.control, s.label, "editor") end
                                Writes(owner, key, s)
                                if owner ~= scope then Writes(scope, key, s) end
                            end
                        end
                    elseif s.control and not (ids[scope] and ids[scope][BareId(s.control)] ~= nil) then
                        unbuilt[scope .. "\t" .. BareId(s.control)] = true
                    end
                end
                if rows and not part.utility and ui:SelectPart(part.key, true, nil, "all") then
                    if ui.entries and ui.currentRows then World.OpenSections(ui) end
                    Settle()
                    Declared(scope, part.key)
                end
            end
            -- The aura-list tool of the scope, opened on each of its lists.
            for _, tool in ipairs(rows and { "buff", "debuff", "custom1", "custom2", "custom3", "custom4", "spells" } or {}) do
                local entry = M.AuraLists.Open(scope, nil, tool) and ui.auraListEntry
                Settle()
                local customID, curated
                for _, widget in ipairs(entry and entry.searchWidgets or {}) do
                    if widget._msuf2TTTitle == "Custom Spell ID" then customID = widget end
                    if widget._msuf2TTTitle == "Target DoT" then curated = widget end
                    local spec, command = widget._msuf2ControlSchema, widget._msuf2CommandAction
                    local control = widget._msuf2RuntimeControlId or spec and spec.id
                    if control then
                        Offer(scope, control, "", "editor")
                        Writes(scope, command and command.settingKey, widget)
                        Acts(scope, command and command.actionKey, widget)
                        SpecWrites(scope, spec, widget)
                    end
                end
                if tool == "custom4" and scope ~= "player" and M.AuraLists.Supports(scope, "Dots on target") then
                    local restriction = "this UnitFrame's unit and your own aura source"
                    assert(curated and curated._msuf2TTBody:find(restriction, 1, true), "DoT dropdown scope on " .. scope)
                    assert(customID and customID._msuf2TooltipWired == "manual" and customID._msuf2TTBody:find(restriction, 1, true),
                        "Custom Spell ID must describe the frame unit and own auras on " .. scope)
                end
                Declared(scope)
                M.AuraLists.Hide(ui)
            end
            if rows then Records_(scope) end
        end
    end
end
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end
local function WalkEditors(rows)
    WalkEditor(assert(M.EditorPilot.Open(GLOBAL), "the frame defaults editor did not open"), rows)
    WalkEditor(assert(M.EditorPilot.Open("player"), "the unit editor did not open"), rows)
    WalkEditor(assert(M.GroupEditor.Open("party"), "the group editor did not open"), rows)
end
WalkEditors(true)

-- Every page 8.0 keeps: built whole the way the search index builds it (lazy sections included), then opened as a click
-- on its tab does. A later build of a page clears its records, so each page is read right after its own build.
local keptPages = { menu_chrome = true }
local function Read()
    Settle()
    Declared()
    Records_()
end
local function ReadKeptPages()
    local names = {}
    for key in pairs(M.pages) do names[#names + 1] = key end
    table.sort(names)
    for _, name in ipairs({ "dashboardScalingOpen", "dashboardRecoveryOpen", "dashboardSupportOpen" }) do M.SetMenuStateValue(name, true) end
    for _, key in ipairs(names) do
        local entry = M.cache[key]
        if not (type(entry) == "table" and entry.editorUI) then
            keptPages[key] = true
            M.InvalidatePage(key)
            M.BuildPageEntry(key, true)
            Read()
            mw:OpenNativePage(key)
            Read()
            -- A kept page built on the editor shell (Swing Timers) builds the rows of the part that is open: every part of
            -- every scope tab, opened as a click on it does.
            -- Its parts are filed as "<page>:<scope tab>" for the part routes of exceptions.tsv.
            local ui, at = M.cache[key] and M.cache[key].editorUI, "page:" .. key
            for _, tab in ipairs(ui and ui.mod.adapter.ScopeTabs() or {}) do
                if not tab.page and (ui.scope == tab.value or ui:SetScope(tab.value)) then
                    for _, part in ipairs(ui.mod.adapter.Parts(tab.value)) do
                        local filed = key .. ":" .. tab.value
                        Member(filed, part.key)
                        for _, s in ipairs(part.settings) do
                            if s.control and (s.ephemeral or s.kind == "tool" or Specs.Row(s, Specs.ScopeOf(ui, s)) ~= nil) then
                                Member(filed, part.key, s.control)
                                Offer(at, s.control, s.label, "page")
                                Writes(at, s.savedKey, s)
                            end
                        end
                        if not part.utility and ui:SelectPart(part.key, true, nil, "all") then
                            if ui.entries and ui.currentRows then World.OpenSections(ui) end
                            Read()
                        end
                    end
                end
            end
        end
    end
    -- Colors shows one category at a time, each with its own preview.
    mw:OpenNativePage("opt_colors")
    Settle()
    local selector = "menu2.opt.colors.advanced.preview.scope.selector"
    for index = 1, #(Records.Get(selector) and Records.Get(selector).widget.buttons or {}) do
        local button = Records.Get(selector).widget.buttons[index]
        button:GetScript("OnClick")(button)
        Read()
    end
    -- The first setup scene takes the Dashboard's place.
    M.OpenUnitFrameSetup()
    Read()
end
ReadKeptPages()

-- Rows the editor offers only in another state of the profile: "Use MSUF" on a castbar that is off, the harmful-only rows
-- of a custom aura group that holds debuffs. Asked again in that state.
local function ReadOtherStates()
    local Backend = core.Castbars.Backend
    for _, tab in ipairs(M.EditorPilot.Open("player").mod.adapter.ScopeTabs()) do
        local unit = tab.value
        local backendKey = unit ~= GLOBAL and Backend.BackendKey(unit)
        if backendKey then env.MSUF_DB.general[backendKey] = "HIDE" end
        for index = 1, 3 do
            local item = unit ~= GLOBAL and core.MSUF_Auras3.MenuModel.CustomContainer(unit, index, true)
            if item then
                M.CustomAuraWorkspaceParts.EnsureItemFields(item)
                item.auraType = "DEBUFF"
            end
        end
    end
    WalkEditors(false)
end
ReadOtherStates()

-- 3. Matching.
local function HasId(row)
    local scope = row.scope == GLOBAL and "*" or row.scope
    if keptPages[row.page] then
        -- A kept page's control stays on that page, or moves into the editor on its scope.
        local page = ids["page:" .. row.page]
        if page and page[row.control] ~= nil then return page[row.control] end
        if scope == "*" then return scopesOf[row.control] and ids["*"][row.control] or nil end
        return ids[scope] and ids[scope][row.control]
    end
    local label = ids[scope] and ids[scope][row.control]
    local prefix = "menu2." .. row.page .. "."
    if label == nil and tails[scope] and row.control:sub(1, #prefix) == prefix then label = tails[scope][row.control:sub(#prefix + 1)] end
    return label
end
-- Where an 8.0 write keeps a 7.0 one: on the control's own scope tab or its kept page; a shared (All frames) control anywhere.
local function Here(row, at) return row.scope == GLOBAL or at == row.scope or at == "page:" .. row.page end
local function HasKeys(row)
    for _, key in ipairs(row.keys) do
        local here = false
        for _, at in pairs(writers[key] or {}) do here = here or Here(row, at) end
        if not here then return false, key end
    end
    return true
end
-- One control of 8.0 that writes every key of the 7.0 button, from the 7.0 control's place (and runs its command, if it has one).
local function HasWriter(row, candidates)
    for writer, at in pairs(candidates or {}) do
        local all = Here(row, at)
        for _, key in ipairs(row.keys) do all = all and writers[key] ~= nil and writers[key][writer] ~= nil end
        if all then return true end
    end
    return false
end
-- "open_page" names no page, so only the control itself keeps such a button.
local GENERIC_ACTION = { open_page = true }

-- exceptions.tsv: scopes (* = any, or a comma list), 7.0 control (* = any text), class, proof, reason, clients (optional: a
-- comma list of the clients it holds on; none = every client). "approved" quotes the owner's decision and its source in the
-- reason ("<file>.md:<line> "..."" or "commit <sha> "...""); its proof is "-", or the route to where the control stays
-- reachable. "replaced" names the 8.0 route to the same destination from the same place. This test walks every route, and a
-- route that does not hold leaves the control lost. Checks join with " + ", arguments with " / "; {scope} and {page} are
-- the 7.0 row's.
local function Set(list)
    local set = {}
    for name in list:gmatch("[^,]+") do set[name] = true end
    return set
end
local function LoadExceptions()
    local list = {}
    for line in Lines("exceptions.tsv") do
        if line:sub(1, 1) ~= "#" then
            local scope, control, class, proof, reason, clients =
                line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t?([^\t]*)$")
            assert(class == "approved" or class == "replaced", "malformed exception line: " .. line)
            assert(class == "replaced" or reason:find("%.md:%d+ \"") or reason:find("^commit %x+ \""),
                "an approval quotes the owner's decision and its source: " .. line)
            assert(class == "approved" or proof ~= "-", "a replacement names its route: " .. line)
            for name in clients:gmatch("[^,]+") do assert(CLIENT_BITS[name], "unknown client " .. name .. ": " .. line) end
            local pattern = "^" .. control:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*") .. "$"
            list[#list + 1] = { scopes = Set(scope), control = control, pattern = pattern, class = class, proof = proof,
                reason = reason, clients = clients ~= "" and Set(clients) or nil, hits = 0, label = scope .. "\t" .. control }
        end
    end
    return list
end
local exceptions = LoadExceptions()
local function Excepted(row)
    for _, exception in ipairs(exceptions) do
        if (exception.scopes["*"] or exception.scopes[row.scope]) and (not exception.clients or exception.clients[flavor])
            and row.control:find(exception.pattern) then
            exception.hits = exception.hits + 1
            return exception
        end
    end
end
local Proofs = {}
-- The scope tab has the part, and the part builds the control when one is named.
function Proofs.part(scope, part, control)
    local list = parts[scope] and parts[scope][part]
    return list ~= nil and (control == nil or list[control] == true)
end
-- A control of that id is offered at that place: a scope tab or "page:<key>".
function Proofs.id(at, control) return ids[at] ~= nil and ids[at][control] ~= nil end
-- A control of the kept page writes the key.
function Proofs.key(page, key)
    for _, at in pairs(writers[key] or {}) do
        if at == "page:" .. page then return true end
    end
    return false
end
-- From the Dashboard, the 7.0 page key (M.SelectPage routes it the same way) opens the editor on that scope tab, and on
-- that part if named. Inside the group editor the aura keys stay in the group editor.
function Proofs.navigate(page, scope, part)
    mw:OpenNativePage("home")
    Settle()
    local ui = M.EditorPilot.Navigate(page)
    Settle()
    return type(ui) == "table" and ui.scope == scope and (part == nil or ui.inspectedKey == part)
end
-- The gear of that preview handle on the scope tab opens the part.
function Proofs.gear(scope, key, part)
    local ui = M.EditorPilot.Open(scope)
    Settle()
    local box = ui and (ui.unitBox or ui.previewBox)
    for _, handle in ipairs(box and box.handles or {}) do
        -- A gear is built on first use (hover, selection or a catalog read): build it the way the hover does.
        local gear = handle._key == key and core.UFPreviewSelection.EnsureGear(handle)
        if gear then
            gear:GetScript("OnClick")(gear)
            Settle()
            return ui.inspectedKey == part
        end
    end
    return false
end
-- The header button of the editor on that scope tab opens its copy dialog (a unit frame's or a group's).
function Proofs.header(scope)
    local ui = M.editorSources["uf_" .. scope] and M.EditorPilot.Open(scope) or M.GroupEditor.Open(scope)
    Settle()
    local button = ui and ui.headerAction
    if not (button and button:IsShown() and button.action) then return false end
    button:GetScript("OnClick")(button)
    Settle()
    local popup = ui.copyPopup
    local shown = popup ~= nil and popup.GetPopup() ~= nil and popup.GetPopup():IsShown()
    if popup then popup.Hide() end
    return shown
end
-- The spell grid (SpellTileGrid) of that group tab's Spell indicators part shows a tile at that slot (in an editor of the
-- menu's size: the inspector paints its rows once it has one).
function Proofs.tile(scope, slot)
    local ui = M.GroupEditor.Open(scope)
    if not ui then return false end
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    Settle()
    if not ui:SelectPart("Spell indicators", true, nil, "all") then return false end
    Settle()
    for _, setting in ipairs(ui.partByKey["Spell indicators"].settings) do
        local grid = setting.control == "menu2.gf_auras.group.spell.tile.slot.1" and ui.unitEditorWidgets[setting.key]
        local tile = grid and grid._tiles[tonumber(slot)]
        if grid then return tile ~= nil and tile:IsShown() end
    end
    return false
end
-- Text Colors moved from a section header to the pinned Global Font row.
function Proofs.fontcolor(page, id)
    if mw:OpenNativePage(page) == false then return false end
    Settle()
    local entry = M.cache[page]
    if M.activeKey ~= page or not (M.frame:IsShown() and entry and entry.wrapper:IsShown()) then return false end
    local ui = entry.fontList
    local pin = ui and ui.pin
    if not (pin and pin.item and pin.item == ui.global and pin.item.scope == "shared" and pin.frame:IsVisible()) then return false end
    -- The offline widget's IsVisible only checks itself.
    local function Visible(frame)
        if not frame then return false end
        while frame do
            if not frame:IsShown() then return false end
            frame = frame:GetParent()
        end
        return true
    end
    local function Click(button)
        local click = Visible(button) and button:IsEnabled() and button:GetScript("OnClick")
        if not click then return false end
        click(button)
        Settle()
        return true
    end
    local W, target, panel, initial = M.Widgets
    local colors, picker = W.OpenContextColors, W.OpenColorContextPicker
    W.OpenContextColors = function(anchor, opts, targets, ...)
        if anchor == pin.dots or (ui.editColors and anchor == ui.editColors and ui.colorRow == pin.item) then target = targets and targets[1] end
        return colors(anchor, opts, targets, ...)
    end
    W.OpenColorContextPicker = function(title, owners, note, owner, ...)
        initial = owner
        panel = picker(title, owners, note, owner, ...)
        return panel
    end
    local clicked = Click(pin.dots)
    local popup = ui.editColors and ui.colorRow == pin.item and ui.colors:IsShown()
    if clicked and not panel and popup then clicked = Click(ui.editColors) end
    W.OpenContextColors, W.OpenColorContextPicker = colors, picker
    local opened = clicked and target and target._msuf2ContextColorId == id and type(target.getRGB) == "function" and type(target.setRGB) == "function"
        and Visible(panel) and initial and panel.owner == initial and initial:IsEnabled() and initial._msuf2ColorLabel == target.label
    if panel and panel:IsShown() then panel:Finish(true) end
    if popup and ui.colors:IsShown() then ui.colors:Hide() end
    Settle()
    return opened == true
end
local proven = {}
local function Proven(route)
    if proven[route] == nil then
        proven[route] = true
        for check in (route .. " + "):gmatch("(.-) %+ ") do
            local kind, rest = check:match("^(%a+) (.+)$")
            local args = {}
            for arg in (rest .. " / "):gmatch("(.-) / ") do args[#args + 1] = arg end
            assert(Proofs[kind], "unknown proof in exceptions.tsv: " .. check)
            proven[route] = proven[route] and Proofs[kind](unpack(args)) == true
        end
    end
    return proven[route]
end
local function Cause(row)
    if unbuilt[row.scope .. "\t" .. row.control] then
        return "8.0 lists the row on this scope but cannot build it (no spec, or not available on this client)"
    end
    local elsewhere = {}
    for scope in pairs(scopesOf[row.control] or {}) do elsewhere[#elsewhere + 1] = scope end
    if #elsewhere > 0 then
        table.sort(elsewhere)
        return "8.0 has the control only on other scopes: " .. table.concat(elsewhere, ", ")
    end
    if ids["*"][row.control] ~= nil then return "8.0 has the control only on another page" end
    return "8.0 has no such control"
end

local losses, approved, replaced, changed, renamed, skipped = {}, {}, {}, {}, {}, { menu = 0, link = 0, hidden = 0 }
local kept, compared = 0, 0
local function Lost(row)
    local exception = Excepted(row)
    local route = exception and exception.proof ~= "-" and (exception.proof:gsub("{scope}", row.scope):gsub("{page}", row.page))
    if exception and (not route or Proven(route)) then
        if observe then observe.migration(row, exception.class, route or exception.reason) end
        if exception.class == "approved" then
            approved[#approved + 1] = row.line .. "\t" .. exception.reason .. (route and "\t8.0: " .. route or "")
        else
            replaced[#replaced + 1] = row.line .. "\t8.0: " .. route
        end
        return
    end
    local cause = exception and "the replacement exceptions.tsv names does not hold" or Cause(row)
    local _, missingKey = HasKeys(row)
    local why = exception and "route " .. route or row.action ~= "" and "no control runs " .. row.action .. " here"
        or missingKey and "nothing here writes " .. missingKey or #row.keys > 0 and "no one control writes all its keys"
    losses[cause] = losses[cause] or {}
    table.insert(losses[cause], row.line .. (why and "\t8.0: " .. why or ""))
end
-- The page layout the editor replaced (accordions, selectors, preview chrome) and the rail's way to such a page have nothing
-- to keep one for one. A few of the menu-state controls run a feature, and those are compared: the copy dialog, a blacklist's
-- preset, the reset of a preview element's offset and the Show all / Preview current choice of the group and the unit status preview.
local FEATURE_ROWS = { "%.copy%.open$", "%.preview%.selection%.reset$", "%.blacklist%.preset%-selection$", "%.status%..*preview%.all$",
    "%.status%..*preview%.current$", "%.status%.preview%.%a+%.all$", "%.status%.preview%.%a+%.current$" }
local function IsFeature(row)
    for _, pattern in ipairs(FEATURE_ROWS) do
        if row.control:find(pattern) then return true end
    end
    return false
end
local function Compare(row)
    local label = HasId(row)
    if label ~= nil then
        kept = kept + 1
        if observe then observe.migration(row, "control", label) end
        if label ~= "" and row.label ~= "" and label ~= row.label and M.Tr(row.label) ~= label then
            renamed[#renamed + 1] = row.line .. "\t8.0: " .. label
        end
        return
    end
    -- A command is kept as that command; a button as one control that writes all its keys; any other control by its keys.
    local covered = false
    if row.action ~= "" then
        covered = not GENERIC_ACTION[row.action] and HasWriter(row, actions[row.action])
    elseif #row.keys > 0 and (row.kind == "button" or row.class == "action") then
        covered = HasWriter(row, writers[row.keys[1]])
    elseif #row.keys > 0 then
        covered = HasKeys(row)
    end
    if covered then
        kept = kept + 1
        if observe then observe.migration(row, "replacement", row.action ~= "" and row.action or table.concat(row.keys, "|")) end
        changed[#changed + 1] = row.line
    else
        Lost(row)
    end
end
local function HiddenHere(row)
    local key = row.keys[1]
    -- The 7.0 manifest predates 12.2. Tagged FrameTime values cannot drive the Quantity status bar used by the projection.
    if key == "general.kickReadyTimeMarker" or key == "general.kickReadyTimeSegment" then
        local supported = not core.Client.TaggedSecrets
        assert(M.SupportsSearchTarget(row.page, key) == supported, "wrong search availability for " .. key)
        if not supported then
            assert(not HasId(row) and not HasKeys(row), "unsupported interrupt time projection offered by the editor: " .. key)
            return true
        end
    end
    -- 7.0 listed these on clients that cannot use them.
    if key and not core.Client.SupportsClassResourceSetting(key)
        or key == "bars.detachedPowerBarWidthMode" and not core.Client.HostsCooldownManager then
        assert(not HasId(row) and not HasKeys(row), "a setting this client cannot use is offered: " .. key)
        return true
    end
    -- 7.0 hides the anchor switch on clients that cannot host the Cooldown Manager.
    return key == "general.anchorToCooldown" and not M.UnitPage.CooldownAnchorSupported()
end
for _, row in ipairs(manifest) do
    local target = row.page == "menu_chrome" and row.control:match("navigation%-(.+)$")
    if row.class == "menu" and not keptPages[row.page] and not IsFeature(row) or target and M.editorSources[target:gsub("-", "_")] then
        if observe then observe.migration(row, "layout", row.class) end
        skipped[row.class] = skipped[row.class] + 1
    elseif HiddenHere(row) then
        if observe then observe.migration(row, "hidden", row.keys[1]) end
        skipped.hidden = skipped.hidden + 1
    else
        compared = compared + 1
        Compare(row)
    end
end

local function Print(title, list)
    table.sort(list)
    print(("== %s (%d)"):format(title, #list))
    for _, line in ipairs(list) do print("  " .. line) end
end
local function Finish()
    print(("menu_7_parity_smoke: %s against 7.0 %s"):format(flavor, provenance))
    print("columns: scope, 7.0 page, kind, control, saved keys, label")
    local causes, lost = {}, 0
    for cause in pairs(losses) do causes[#causes + 1] = cause end
    table.sort(causes)
    for _, cause in ipairs(causes) do
        lost = lost + #losses[cause]
        Print("LOST: " .. cause, losses[cause])
    end
    Print("owner-approved removals", approved)
    Print("replaced: the 8.0 route this test walked", replaced)
    if report then
        local stale = {}
        for _, exception in ipairs(exceptions) do
            if exception.hits == 0 and (not exception.clients or exception.clients[flavor]) then stale[#stale + 1] = exception.label end
        end
        Print("kept by another control that writes the same keys", changed)
        Print("renamed labels", renamed)
        print(("not compared: %d menu-state controls of 7.0 pages the editor replaced, %d rail links to such a page, %d switches unavailable on this client build")
            :format(skipped.menu, skipped.link, skipped.hidden))
        Print("exceptions that match nothing on this client", stale)
    end
    print(("%d of %d 7.0 controls kept, %d replaced, %d owner-approved, %d lost"):format(kept, compared, #replaced, #approved, lost))
    if lost > 0 then error("menu_7_parity_smoke: " .. flavor .. ": " .. lost .. " controls of the 7.0 menu are missing in 8.0 (listed above)", 0) end
    print("menu_7_parity_smoke: " .. flavor .. " passed (" .. compared .. " checks)")
end
if observe then
    assert(not next(losses), "current menu failed its client-scoped parity check: " .. flavor)
else
    Finish()
end
